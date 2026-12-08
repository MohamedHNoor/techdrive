class OrganizationMembership < ApplicationRecord
  belongs_to :user
  belongs_to :client_organization
  belongs_to :invited_by, class_name: "User", optional: true

  enum :role, { owner: "owner", collaborator: "collaborator" }, validate: true

  scope :active, -> { where(deactivated_at: nil) }

  # A-05: owners have both flags, so they are stored that way too. Demoting an
  # owner applies whatever flags are set alongside the new role.
  before_validation -> { self.billing_contact = self.approver = true }, if: :owner?

  validates :client_organization_id, uniqueness: { scope: :user_id }
  # A blank form value casts to nil, which the NOT NULL columns would refuse with an exception.
  validates :billing_contact, :approver, inclusion: { in: [ true, false ] }
  validate :user_is_not_staff

  def active? = deactivated_at.nil?

  # Ends this organisation's access at the user's next request; the account and
  # its other memberships are untouched. A second call changes nothing.
  def deactivate!(by:)
    change_access!(deactivated_at: Time.current, change: "deactivated", by: by) if active?
  end

  def reactivate!(by:)
    change_access!(deactivated_at: nil, change: "reactivated", by: by) unless active?
  end

  # Owners hold both flags (A-05). Rows saved before the rule above may still store false.
  def billing_contact? = owner? || super
  def approver? = owner? || super

  private
    def change_access!(deactivated_at:, change:, by:)
      transaction do
        update!(deactivated_at: deactivated_at)
        AuditLog.record!(action: "organization_membership.changed", actor: by, auditable: self,
          client_organization: client_organization, metadata: { change: change })
      end
    end

    # ADR-024: one account is never both staff and a client contact. For a saved
    # user the check locks the user row first, so it serializes with a concurrent
    # staff membership for the same user (StaffMembership does the same).
    def user_is_not_staff
      return unless user

      staff = if user.new_record?
        user.staff_membership.present?
      else
        User.where(id: user_id).lock.pick(:id)
        StaffMembership.exists?(user_id: user_id)
      end
      errors.add(:user, "is a staff member and cannot belong to a client organisation") if staff
    end
end
