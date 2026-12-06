class StaffMembership < ApplicationRecord
  belongs_to :user

  # Roles other than admin are job labels; access comes from the staff flags.
  # The single administrator is created only by bin/rails techdrive:create_admin.
  enum :role, { admin: "admin", staff: "staff", developer: "developer", customer_support: "customer_support",
    bookkeeper: "bookkeeper" }, validate: true

  ASSIGNABLE_ROLES = %w[ staff developer customer_support bookkeeper ].freeze

  # Flags the forms pre-tick when a role is picked. The role still grants nothing;
  # only the saved flags do.
  ROLE_DEFAULT_FLAGS = {
    "staff" => [],
    "developer" => [],
    "customer_support" => %w[ access_support ],
    "bookkeeper" => %w[ view_finance manage_finance ]
  }.freeze

  normalizes :job_title, with: ->(title) { title.strip.presence }

  validates :user_id, uniqueness: true
  # Staff management can pick a job role but never make anyone the administrator.
  validates :role, inclusion: { in: ASSIGNABLE_ROLES }, on: :staff_management, if: :will_save_change_to_role?
  validate :manage_finance_requires_view_finance
  validate :user_is_not_a_client

  def active? = deactivated_at.nil?
  def role_label = admin? ? "Administrator" : role.humanize

  private
    def manage_finance_requires_view_finance
      errors.add(:can_manage_finance, "requires view finance") if can_manage_finance? && !can_view_finance?
    end

    # ADR-024: one account is never both staff and a client contact. For a saved
    # user the check locks the user row first, so it serializes with a concurrent
    # organisation membership for the same user (OrganizationMembership does the same).
    def user_is_not_a_client
      return unless user

      client = if user.new_record?
        user.organization_memberships.any?(&:active?)
      else
        User.where(id: user_id).lock.pick(:id)
        OrganizationMembership.active.exists?(user_id: user_id)
      end
      errors.add(:user, "belongs to a client organisation and cannot be staff") if client
    end
end
