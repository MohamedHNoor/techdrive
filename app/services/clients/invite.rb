# Adds a person to a client organisation as a contact (docs/authorization.md
# §3.1, §6). A new address gets an account with an unusable random password and
# an invitation link. An account whose invitation is still pending gets a fresh
# link, which kills the earlier one. An account that has accepted gets access
# and an email saying so. Staff accounts (ADR-024), deactivated accounts and
# people who are already contacts of the organisation are refused. Also the
# invite form's model, so each error sits on the field that caused it.
class Clients::Invite
  include ActiveModel::Model
  include ActiveModel::Attributes

  USER_ATTRIBUTES = %i[ name email_address ].freeze
  MEMBERSHIP_ATTRIBUTES = %i[ role billing_contact approver ].freeze
  STAFF_MESSAGE = "belongs to a TechDrive staff member, who can't also be a client contact".freeze

  attribute :name, :string
  attribute :email_address, :string
  attribute :role, :string, default: "collaborator"
  attribute :billing_contact, :boolean, default: false
  attribute :approver, :boolean, default: false

  attr_reader :membership

  def self.model_name = ActiveModel::Name.new(self, nil, "Contact")

  # Returns true once the contact is saved and their email enqueued.
  def save(organization:, invited_by:)
    saved = OrganizationMembership.transaction { save_without_sending(organization:, invited_by:) }
    deliver if saved
    saved
  rescue ActiveRecord::RecordNotUnique
    # Another request took the address, or added the same contact, between the check and the insert.
    errors.add(:email_address, :taken)
    false
  end

  # Saves the account, the membership and their audit entries without sending
  # anything, so a caller can save inside its own transaction and #deliver once
  # that commits (lead conversion, feature 23). Returns false with errors when
  # the contact is refused; a duplicate insert raises ActiveRecord::RecordNotUnique.
  def save_without_sending(organization:, invited_by:)
    @organization = organization
    @invited_by = invited_by
    build_records(invited_by)
    return false unless records_valid?

    @user.save! if @user.new_record? || @user.changed?
    @membership.save!
    record_audit(invited_by)
    true
  end

  # Enqueues the invitation, or the access notice for an account that already
  # accepted one, for the saved contact.
  def deliver = InvitationMailer.client_invitation(@membership, invited_by: @invited_by).deliver_later

  # True when the email carries an invitation link rather than an access notice.
  def invitation_link_sent? = @user.invitation_pending?

  private
    def build_records(invited_by)
      @user = User.find_by(email_address: email_address) || User.new(name: name, email_address: email_address,
        password: SecureRandom.base58(32))
      # A new sent time replaces any earlier link (the token embeds it).
      @user.invitation_sent_at = Time.current if @user.invitation_pending?
      @membership = OrganizationMembership.new(client_organization: @organization, user: @user, invited_by: invited_by,
        **attributes.symbolize_keys.slice(*MEMBERSHIP_ATTRIBUTES))
    end

    def records_valid?
      # An existing account's row is locked before the checks below, so two
      # requests adding the same person (two invites, or an invite and a lead
      # conversion) take turns here, and the second sees the first's membership
      # as a form error instead of failing on save (F-57). The row isn't
      # reloaded, which would drop the new invitation time set above.
      User.where(id: @user.id).lock.pick(:id) if @user.persisted?
      # An existing account keeps its own name; only a new one is checked.
      @user.validate if @user.new_record?
      @user.errors.each { |error| errors.import(error) if USER_ATTRIBUTES.include?(error.attribute) }

      if (refusal = existing_account_refusal)
        errors.add(:email_address, refusal)
      else
        @membership.validate
        @membership.errors.each { |error| errors.import(error) if MEMBERSHIP_ATTRIBUTES.include?(error.attribute) }
        errors.add(:email_address, STAFF_MESSAGE) if @membership.errors.include?(:user)
      end
      errors.empty?
    end

    def existing_account_refusal
      return if @user.new_record?

      if @user.staff_membership.present?
        STAFF_MESSAGE
      elsif @user.deactivated?
        "belongs to a deactivated account"
      elsif (existing = @organization.organization_memberships.find_by(user: @user))
        existing.active? ? "belongs to an existing contact of this client" :
          "belongs to a deactivated contact of this client. Reactivate them instead"
      end
    end

    def record_audit(invited_by)
      AuditLog.record!(action: "organization_membership.changed", actor: invited_by, auditable: @membership,
        client_organization: @organization,
        metadata: { change: "added", **@membership.attributes.symbolize_keys.slice(*MEMBERSHIP_ATTRIBUTES) })
      return unless invitation_link_sent?

      AuditLog.record!(action: "user.invited", actor: invited_by, auditable: @user, client_organization: @organization,
        metadata: { organization_membership_id: @membership.id, role: @membership.role })
    end
end
