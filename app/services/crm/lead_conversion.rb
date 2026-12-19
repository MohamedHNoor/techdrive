module Crm
  # Converts a Won lead into a client, once (docs/architecture.md §6.2, PRD
  # §6.4, feature 23). Under the lead's row lock it checks the lead is still a
  # current Won lead that isn't converted, then creates a client organisation
  # from the lead or links an existing one (under that organisation's lock), and
  # adds the lead's contact person to it through Clients::Invite. A person who is
  # already an active contact of that organisation is linked as they are. The
  # lead records who converted it into which organisation, with a timeline entry
  # and a lead.converted audit entry. The invitation or access email is sent
  # only once all of that commits. The lock order is lead, then organisation.
  #
  # Also the conversion form's model, so each error sits on its own field.
  class LeadConversion
    include ActiveModel::Model
    include ActiveModel::Attributes

    CHOICES = %w[ new existing ].freeze
    ORGANIZATION_FIELDS = { name: :organization_name, country: :country, default_currency: :country }.freeze
    CONTACT_FIELDS = { name: :contact_name, email_address: :contact_email, role: :role }.freeze
    PICKED_WITH_NEW = "must be left blank to create a new organisation. To link this one, choose Existing organisation".freeze
    LABELS = { organization_choice: "Client organisation", organization_name: "Organisation name",
               client_organization_id: "Organisation", contact_name: "Contact name", contact_email: "Contact email" }.freeze

    attribute :organization_choice, :string, default: "new"
    attribute :organization_name, :string
    attribute :country, :string
    attribute :client_organization_id, :string
    attribute :contact_name, :string
    attribute :contact_email, :string
    attribute :role, :string, default: "owner"

    validates :organization_choice, inclusion: { in: CHOICES }

    attr_reader :lead, :organization, :membership, :invite

    def self.model_name = ActiveModel::Name.new(self, nil, "Conversion")
    def self.human_attribute_name(attribute, options = {}) = LABELS.fetch(attribute.to_sym) { super }

    # The form as it first appears, filled from the lead.
    def self.for(lead)
      new(lead, organization_name: lead.company_name || lead.contact_name, country: lead.country,
                contact_name: lead.contact_name, contact_email: lead.email)
    end

    def initialize(lead, attributes = {})
      @lead = lead
      super(attributes)
    end

    # :converted, :already_converted, :not_convertible, or :invalid with the
    # reasons on the form's fields.
    def call(by:)
      result = Lead.transaction do
        # The lock reloads the lead, so everything below reads the committed row.
        lead.lock!
        next :already_converted if lead.converted?
        next :not_convertible unless lead.convertible?
        next :invalid unless valid? && (@organization = locked_or_new_organization)

        @organization_created = organization.new_record?
        organization.save! if @organization_created
        raise ActiveRecord::Rollback unless add_contact(by)

        record(by)
        :converted
      end || :invalid
      # After the commit, so a conversion that rolled back never emails.
      invite&.deliver if result == :converted
      result
    rescue ActiveRecord::RecordNotUnique
      # Another request took the contact's address, or added the same contact, meanwhile.
      errors.add(:contact_email, :taken)
      :invalid
    end

    # True when the contact was added now, so an email goes to them.
    def invited? = invite.present?
    def organization_created? = @organization_created

    private
      # An existing organisation is read again under its lock, so one archived
      # meanwhile is refused rather than linked.
      def locked_or_new_organization
        if organization_choice == "new"
          # A pick from the Existing list with New still chosen is refused, not
          # ignored: the conversion can't be undone (F-58).
          return new_organization if client_organization_id.blank?

          errors.add(:client_organization_id, PICKED_WITH_NEW)
          return
        end

        if client_organization_id.blank?
          errors.add(:client_organization_id, "must be chosen")
          return
        end

        existing = ClientOrganization.find_by(id: client_organization_id)
        if existing.nil?
          errors.add(:client_organization_id, "must be chosen from the list")
          return
        end

        # A share lock: an archive's update still waits for it, so the re-check
        # below holds, but the foreign-key locks that adding a contact takes
        # don't. The Contacts tab locks the person's user row before it reaches
        # the organisation, so an update lock here could deadlock with it (F-57).
        existing.lock!("FOR SHARE")
        if existing.archived?
          errors.add(:client_organization_id, "has been archived")
          return
        end

        existing
      end

      def new_organization
        candidate = ClientOrganization.new(name: organization_name, country: country)
        return candidate if candidate.valid?

        candidate.errors.each { |error| errors.import(error, attribute: ORGANIZATION_FIELDS.fetch(error.attribute, :base)) }
        nil
      end

      def add_contact(by)
        user = User.find_by(email_address: contact_email) if contact_email.present?
        @membership = organization.organization_memberships.active.find_by(user:) if user
        return true if membership

        @invite = Clients::Invite.new(name: contact_name, email_address: contact_email, role:)
        if invite.save_without_sending(organization:, invited_by: by)
          @membership = invite.membership
          return true
        end

        invite.errors.each { |error| errors.import(error, attribute: CONTACT_FIELDS.fetch(error.attribute, :base)) }
        @invite = nil
        false
      end

      def record(by)
        converted_at = Time.current
        lead.update!(converted_at:, converted_by: by, client_organization: organization)
        lead.lead_activities.create!(kind: "conversion", actor: by, occurred_at: converted_at,
                                     metadata: { "client_organization_id" => organization.id, "client_organization_name" => organization.name,
                                                 "organization_created" => organization_created?, "contact_invited" => invited? })
        AuditLog.record!(action: "lead.converted", actor: by, auditable: lead, client_organization: organization,
                         metadata: { "client_organization_id" => organization.id, "organization_created" => organization_created?,
                                     "organization_membership_id" => membership.id, "contact_invited" => invited? })
      end
  end
end
