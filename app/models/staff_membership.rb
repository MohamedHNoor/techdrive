class StaffMembership < ApplicationRecord
  belongs_to :user

  enum :role, { admin: "admin", staff: "staff" }, validate: true

  validates :user_id, uniqueness: true
  validate :manage_finance_requires_view_finance

  def active? = deactivated_at.nil?

  private
    def manage_finance_requires_view_finance
      errors.add(:can_manage_finance, "requires view finance") if can_manage_finance? && !can_view_finance?
    end
end
