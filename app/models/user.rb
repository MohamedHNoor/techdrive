class User < ApplicationRecord
  MINIMUM_PASSWORD_LENGTH = 8

  has_secure_password
  has_many :sessions, dependent: :destroy
  has_one :staff_membership
  has_many :organization_memberships
  has_many :client_organizations, through: :organization_memberships

  scope :active, -> { where(deactivated_at: nil) }

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  validates :name, presence: true
  validates :email_address, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP, allow_blank: true },
    uniqueness: { case_sensitive: false }
  validates :time_zone, inclusion: { in: ActiveSupport::TimeZone::MAPPING.values.uniq }
  validates :password, length: { minimum: MINIMUM_PASSWORD_LENGTH }, allow_nil: true
  # has_secure_password ignores a blank password on update; a reset must set one.
  validates :password, presence: true, on: :password_reset

  STAFF_FLAGS = %i[ manage_leads manage_content view_finance manage_finance ].freeze

  def deactivated? = deactivated_at.present?
  def active? = !deactivated?

  # Saves the new password, ends every session and records the reset together;
  # returns false with errors when the password is invalid.
  def reset_password(password:, password_confirmation:)
    self.password = password
    self.password_confirmation = password_confirmation

    transaction do
      next false unless save(context: :password_reset)

      sessions.destroy_all
      AuditLog.record!(action: "password.reset", actor: self, auditable: self)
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

  # Roles need an active account and an active membership (docs/authorization.md §2).
  def staff? = active? && staff_membership&.active? == true
  def admin? = staff? && staff_membership.admin?
  def client? = active? && active_organization_memberships.exists?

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
