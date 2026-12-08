# Sends a pending contact's invitation again. The new sent time kills the old link.
class Admin::ClientOrganizations::Contacts::InvitationsController < Admin::BaseController
  # Checked before any lookup, so refused staff always get 403, never 404.
  before_action { authorize [ :admin, ClientOrganization ], :update? }

  def create
    organization = policy_scope([ :admin, ClientOrganization ]).find(params[:client_organization_id])
    membership = organization.organization_memberships.includes(:user).find(params[:contact_id])
    authorize [ :admin, membership ], :resend_invitation?
    user = membership.user

    User.transaction do
      user.update!(invitation_sent_at: Time.current)
      AuditLog.record!(action: "user.invited", actor: Current.user, auditable: user, client_organization: organization,
        metadata: { organization_membership_id: membership.id, role: membership.role, resent: true })
    end
    InvitationMailer.client_invitation(membership, invited_by: Current.user).deliver_later

    redirect_to edit_admin_client_organization_contact_path(organization, membership),
      notice: "Invitation sent again to #{user.email_address}.", status: :see_other
  end
end
