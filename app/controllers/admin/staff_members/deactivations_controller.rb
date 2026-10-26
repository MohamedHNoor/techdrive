# Deactivating ends every session of the account; reactivating lets it sign in again.
class Admin::StaffMembers::DeactivationsController < Admin::BaseController
  # Checked before any lookup, so other staff always get 403, never 404.
  before_action { authorize [ :admin, StaffMembership ], :update? }
  before_action :set_staff_membership

  def create
    authorize [ :admin, @staff_membership ], :deactivate?
    @staff_membership.user.deactivate!(by: Current.user)

    redirect_to edit_admin_staff_member_path(@staff_membership),
      notice: "#{@staff_membership.user.name} is deactivated and signed out everywhere.", status: :see_other
  end

  def destroy
    authorize [ :admin, @staff_membership ], :reactivate?
    @staff_membership.user.reactivate!(by: Current.user)

    redirect_to edit_admin_staff_member_path(@staff_membership),
      notice: "#{@staff_membership.user.name} is reactivated and can sign in again.", status: :see_other
  end

  private
    def set_staff_membership
      @staff_membership = policy_scope([ :admin, StaffMembership ]).includes(:user).find(params[:staff_member_id])
    end
end
