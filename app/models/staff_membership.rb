class StaffMembership < ApplicationRecord
  belongs_to :user

  enum :role, { admin: "admin", staff: "staff" }, validate: true

  validates :user_id, uniqueness: true
  validate :manage_finance_requires_view_finance
  validate :user_is_not_a_client

  def active? = deactivated_at.nil?

  private
    def manage_finance_requires_view_finance
      errors.add(:can_manage_finance, "requires view finance") if can_manage_finance? && !can_view_finance?
    end

    # ADR-024: one account is never both staff and a client contact.
    def user_is_not_a_client
      errors.add(:user, "belongs to a client organisation and cannot be staff") if user&.organization_memberships&.any?(&:active?)
    end
end
