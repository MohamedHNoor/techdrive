# The enquiries sent through the website's form at /contact, newest first.
# Read-only: the CRM features (18 onward) add editing and the pipeline.
class Admin::EnquiriesController < Admin::BaseController
  # Checked before any lookup, so staff without access always get 403, never 404.
  before_action { authorize [ :admin, Lead ] }

  def index
    @leads = policy_scope([ :admin, Lead ]).enquiries
  end

  def show
    @lead = policy_scope([ :admin, Lead ]).source_website.find(params[:id])
  end
end
