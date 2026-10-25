class OrganizationMembership < ApplicationRecord
  belongs_to :user
  belongs_to :client_organization

  enum :role, { owner: "owner", collaborator: "collaborator" }, validate: true

  scope :active, -> { where(deactivated_at: nil) }

  validates :client_organization_id, uniqueness: { scope: :user_id }
  validate :user_is_not_staff

  def active? = deactivated_at.nil?

  # Owners hold both flags implicitly (A-05).
  def billing_contact? = owner? || super
  def approver? = owner? || super

  private
    # ADR-024: one account is never both staff and a client contact.
    def user_is_not_staff
      errors.add(:user, "is a staff member and cannot belong to a client organisation") if user&.staff_membership.present?
    end
end
