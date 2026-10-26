# Sends a pending invitation again. The new sent time invalidates the old link.
class Admin::StaffMembers::InvitationsController < Admin::BaseController
  # Checked before any lookup, so other staff always get 403, never 404.
  before_action { authorize [ :admin, StaffMembership ], :update? }

  def create
    staff_membership = policy_scope([ :admin, StaffMembership ]).includes(:user).find(params[:staff_member_id])
    authorize [ :admin, staff_membership ], :resend_invitation?
    user = staff_membership.user

    User.transaction do
      user.update!(invitation_sent_at: Time.current)
      AuditLog.record!(action: "user.invited", actor: Current.user, auditable: user, metadata: { resent: true })
    end
    InvitationMailer.staff_invitation(user, invited_by: Current.user).deliver_later

    redirect_to edit_admin_staff_member_path(staff_membership), notice: "Invitation sent again to #{user.email_address}.",
      status: :see_other
  end
end
