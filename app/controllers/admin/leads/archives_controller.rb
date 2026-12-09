# Archive (create) and restore (destroy) a lead (docs/authorization.md §3.1,
# Leads). Archiving takes it off the pipeline and the lead list; it is never
# deleted. Both are edits, and each changes nothing when already done.
class Admin::Leads::ArchivesController < Admin::BaseController
  # Checked before any lookup, so refused users always get 403, never 404.
  before_action { authorize [ :admin, Lead ], :update? }
  before_action :set_lead

  def create
    @lead.archive!(by: Current.user)
    redirect_to admin_lead_path(@lead), notice: "Archived #{@lead.contact_name}."
  end

  def destroy
    @lead.restore!(by: Current.user)
    redirect_to admin_lead_path(@lead), notice: "Restored #{@lead.contact_name}."
  end

  private
    def set_lead
      @lead = policy_scope([ :admin, Lead ]).find(params[:lead_id])
    end
end
