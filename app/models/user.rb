class User < ApplicationRecord
  MINIMUM_PASSWORD_LENGTH = 8

  INVITATION_LIFETIME = 7.days

  has_secure_password
  has_many :sessions, dependent: :destroy
  has_one :staff_membership
  has_many :organization_memberships
  has_many :client_organizations, through: :organization_memberships
  has_many :notifications, foreign_key: :recipient_id, inverse_of: :recipient

  scope :active, -> { where(deactivated_at: nil) }
  # Who a lead can be assigned to (feature 19b): every active account with an
  # active staff membership, the administrator included, by name.
  scope :assignable, -> { active.joins(:staff_membership).where(staff_memberships: { deactivated_at: nil }).order(:name) }
  # The assignable users staff_can?(:manage_leads) admits: the administrator and
  # staff with the flag. They are told about new enquiries.
  scope :lead_managers, -> { assignable.where("staff_memberships.role = 'admin' OR staff_memberships.can_manage_leads") }

  # Single use and replaced on resend: accepting or resending changes the
  # embedded values, which invalidates every earlier link.
  generates_token_for :invitation, expires_in: INVITATION_LIFETIME do
    [ invitation_sent_at, invitation_accepted_at ]
  end

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  validates :name, presence: true
  validates :email_address, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true },
    uniqueness: { case_sensitive: false }
  validates :time_zone, inclusion: { in: ActiveSupport::TimeZone::MAPPING.values.uniq }
  validates :password, length: { minimum: MINIMUM_PASSWORD_LENGTH }, allow_nil: true
  # has_secure_password ignores a blank password on update; a reset or an
  # accepted invitation must set one.
  validates :password, presence: true, on: %i[ password_reset invitation ]

  # docs/authorization.md §2.1. The last four are enforced by the features that build their screens.
  STAFF_FLAGS = %i[ manage_leads manage_content view_finance manage_finance
                   access_support manage_projects approve_time view_reports ].freeze

  def deactivated? = deactivated_at.present?
  def active? = !deactivated?
  def invitation_pending? = invitation_accepted_at.nil?

  def account_status
    if deactivated? then "deactivated"
    elsif invitation_pending? then "invited"
    else "active"
    end
  end

  # Saves the new password, ends every session and records the reset together;
  # returns false with errors when the password is invalid.
  def reset_password(password:, password_confirmation:)
    self.password = password
    self.password_confirmation = password_confirmation
    # Choosing a password from the emailed link proves the address, as an invitation would.
    self.invitation_accepted_at ||= Time.current

    transaction do
      next false unless save(context: :password_reset)

      sessions.destroy_all
      AuditLog.record!(action: "password.reset", actor: self, auditable: self)
      true
    end
  end

  # Changes the password after checking the current one, then ends every other
  # session; returns false with errors (current_password "is incorrect") otherwise.
  def change_password(current_password:, password:, password_confirmation:, keep:)
    unless authenticate(current_password.to_s)
      errors.add(:current_password, "is incorrect")
      return false
    end

    self.password = password
    self.password_confirmation = password_confirmation

    transaction do
      next false unless save(context: :password_reset)

      ended = sessions.where.not(id: keep.id).destroy_all.size
      AuditLog.record!(action: "password.changed", actor: self, auditable: self, metadata: { sessions_ended: ended })
      true
    end
  end

  # Sets the invitee's first password; returns false with errors when it is invalid.
  def accept_invitation(password:, password_confirmation:)
    self.password = password
    self.password_confirmation = password_confirmation
    self.invitation_accepted_at = Time.current

    transaction do
      next false unless save(context: :invitation)

      AuditLog.record!(action: "user.invitation_accepted", actor: self, auditable: self)
      true
    end
  end

  # Ends every session at once; a second call changes nothing.
  def deactivate!(by:)
    return if deactivated?

    transaction do
      update!(deactivated_at: Time.current)
      sessions.destroy_all
      AuditLog.record!(action: "user.deactivated", actor: by, auditable: self)
    end
  end

  # A second call changes nothing. A pending invitation's link stays dead: the
  # cleared sent time no longer matches it, so the administrator resends a new one.
  def reactivate!(by:)
    return if active?

    transaction do
      update!(deactivated_at: nil, invitation_sent_at: (invitation_sent_at unless invitation_pending?))
      AuditLog.record!(action: "user.reactivated", actor: by, auditable: self)
    end
  end

  # Roles need an active account and an active membership (docs/authorization.md §2).
  def staff? = active? && staff_membership&.active? == true
  def admin? = staff? && staff_membership.admin?
  # Memoized: the portal gate and every portal policy ask this in one request.
  def client? = @client.nil? ? (@client = active? && active_organization_memberships.exists?) : @client

  def reload(...)
    @client = nil
    super
  end

  # Administrators have every capability; staff need the flag.
  def staff_can?(flag)
    raise ArgumentError, "unknown staff flag: #{flag}" unless STAFF_FLAGS.include?(flag.to_sym)

    admin? || (staff? && staff_membership.public_send(:"can_#{flag}?"))
  end

  def active_organization_memberships = organization_memberships.active

  def organization_membership_for(organization)
    active_organization_memberships.find_by(client_organization: organization) if active?
  end
end
