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
    @organization = organization
    build_records(invited_by)
    return false unless records_valid?

    OrganizationMembership.transaction do
      @user.save! if @user.new_record? || @user.changed?
      @membership.save!
      record_audit(invited_by)
    end

    InvitationMailer.client_invitation(@membership, invited_by: invited_by).deliver_later
    true
  rescue ActiveRecord::RecordNotUnique
    # Another request took the address, or added the same contact, between the check and the insert.
    errors.add(:email_address, :taken)
    false
  end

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
