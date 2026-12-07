# The overview's Contacts tab: the organisation's memberships, read-only until
# feature 17b adds invitations and contact management.
class Admin::ClientOrganizations::ContactsController < Admin::BaseController
  # Checked before any lookup, so refused staff always get 403, never 404.
  before_action { authorize [ :admin, ClientOrganization ], :show? }

  def index
    @organization = policy_scope([ :admin, ClientOrganization ]).find(params[:client_organization_id])
    @memberships = @organization.organization_memberships.joins(:user).preload(:user)
      .order(Arel.sql("organization_memberships.role = 'owner' DESC")).merge(User.order(:name)).order(:id)
  end
end
