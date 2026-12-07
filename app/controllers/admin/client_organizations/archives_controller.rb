# Archive (create) and restore (destroy). Archiving only moves the organisation
# to the archived list; its contacts keep their portal access, which feature 17b
# removes per contact. Both are edits, and each changes nothing when already done.
class Admin::ClientOrganizations::ArchivesController < Admin::BaseController
  # Checked before any lookup, so refused staff always get 403, never 404.
  before_action { authorize [ :admin, ClientOrganization ], :update? }
  before_action :set_organization

  def create
    @organization.archive!
    redirect_to admin_client_organization_path(@organization), notice: "Archived #{@organization.name}."
  end

  def destroy
    @organization.restore!
    redirect_to admin_client_organization_path(@organization), notice: "Restored #{@organization.name}."
  end

  private
    def set_organization
      @organization = policy_scope([ :admin, ClientOrganization ]).find(params[:client_organization_id])
    end
end
