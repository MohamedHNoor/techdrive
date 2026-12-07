class OrganizationMembership < ApplicationRecord
  belongs_to :user
  belongs_to :client_organization
  belongs_to :invited_by, class_name: "User", optional: true

  enum :role, { owner: "owner", collaborator: "collaborator" }, validate: true

  scope :active, -> { where(deactivated_at: nil) }

  validates :client_organization_id, uniqueness: { scope: :user_id }
  validate :user_is_not_staff

  def active? = deactivated_at.nil?

  # Owners hold both flags implicitly (A-05).
  def billing_contact? = owner? || super
  def approver? = owner? || super

  private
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
