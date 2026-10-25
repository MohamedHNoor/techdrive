class Client::DashboardsController < Client::BaseController
  def show
    authorize [ :client, :dashboard ], :show?
    @organizations = ClientOrganization.where(id: Current.user.active_organization_memberships.select(:client_organization_id)).order(:name)
  end
end
