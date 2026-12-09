# Where a stage change goes back to: the pipeline when it came from there,
# otherwise the lead's page. Only the literal "pipeline" is read, so the
# parameter can never send anyone to another address.
module Admin::Leads::ReturnPath
  extend ActiveSupport::Concern

  included do
    helper_method :from_pipeline?, :return_params, :return_path
  end

  private
    def from_pipeline? = params[:return_to] == "pipeline"
    def return_params = from_pipeline? ? { return_to: "pipeline" } : {}
    def return_path(lead) = from_pipeline? ? admin_leads_pipeline_path : admin_lead_path(lead)

    # Back on the pipeline, the moved card's link is brought into view and
    # focused, so a keyboard user keeps their place.
    def return_to_origin(lead, **messages)
      messages[:flash] = { scroll_to: helpers.dom_id(lead, :card) } if from_pipeline?
      redirect_to return_path(lead), **messages
    end
end
