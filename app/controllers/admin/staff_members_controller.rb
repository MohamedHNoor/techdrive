# The administrator invites staff and sets their job title and permissions.
# The role is a job label; the admin role is never assignable here (docs/authorization.md §2).
class Admin::StaffMembersController < Admin::BaseController
  AUDITED_ATTRIBUTES = Staff::Invite::MEMBERSHIP_ATTRIBUTES.map(&:to_s).freeze

  # Checked before any lookup, so other staff always get 403, never 404.
  before_action { authorize [ :admin, StaffMembership ] }
  before_action :set_staff_membership, only: %i[ edit update ]

  def index
    @staff_memberships = policy_scope([ :admin, StaffMembership ]).joins(:user).preload(:user).merge(User.order(:name))
  end

  def new
    @invite = Staff::Invite.new
  end

  def create
    @invite = Staff::Invite.new(params.expect(staff_member: [ *Staff::Invite::USER_ATTRIBUTES, *Staff::Invite::MEMBERSHIP_ATTRIBUTES ]))

    if @invite.save(invited_by: Current.user)
      redirect_to admin_staff_members_path, notice: "Invitation sent to #{@invite.user.email_address}."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit
  end

  def update
    @staff_membership.assign_attributes(staff_membership_params)

    if save_with_audit
      redirect_to admin_staff_members_path, notice: "Saved #{@staff_membership.user.name}."
    else
      render :edit, status: :unprocessable_content
    end
  end

  private
    def set_staff_membership
      @staff_membership = policy_scope([ :admin, StaffMembership ]).includes(:user).find(params[:id])
    end

    # The administrator keeps their role and already has every permission, so only the job title applies.
    def staff_membership_params
      permitted = @staff_membership.admin? ? %i[ job_title ] : AUDITED_ATTRIBUTES.map(&:to_sym)
      params.expect(staff_member: permitted)
    end

    def save_with_audit
      changes = @staff_membership.changes.slice(*AUDITED_ATTRIBUTES)

      StaffMembership.transaction do
        next false unless @staff_membership.save(context: :staff_management)

        if changes.any?
          AuditLog.record!(action: "staff.permissions_changed", actor: Current.user, auditable: @staff_membership.user,
            metadata: { changes: changes })
        end
        true
      end
    end
end
