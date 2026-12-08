# Deactivating a contact ends their access to this organisation; their account
# and other memberships are untouched. Reactivating restores it.
class Admin::ClientOrganizations::Contacts::DeactivationsController < Admin::BaseController
  # Checked before any lookup, so refused staff always get 403, never 404.
  before_action { authorize [ :admin, ClientOrganization ], :update? }
  before_action :set_membership

  def create
    authorize [ :admin, @membership ], :deactivate?
    @membership.deactivate!(by: Current.user)

    redirect_to edit_admin_client_organization_contact_path(@organization, @membership), status: :see_other,
      notice: "#{@membership.user.name} is deactivated and can no longer see #{@organization.name} in the portal."
  end

  def destroy
    authorize [ :admin, @membership ], :reactivate?
    @membership.reactivate!(by: Current.user)

    redirect_to edit_admin_client_organization_contact_path(@organization, @membership), status: :see_other,
      notice: "#{@membership.user.name} is reactivated and can see #{@organization.name} in the portal again."
  end

  private
    def set_membership
      @organization = policy_scope([ :admin, ClientOrganization ]).find(params[:client_organization_id])
      @membership = @organization.organization_memberships.includes(:user).find(params[:contact_id])
    end
end
