# Moves a lead to another stage (docs/authorization.md §3.1, Leads: stage
# change), from a pipeline card or the lead's page. Lost needs a reason, so it
# goes through the Mark as lost page (Leads::LossesController) instead.
class Admin::Leads::StagesController < Admin::BaseController
  include Admin::Leads::ReturnPath

  # Checked before any lookup, so refused users always get 403, never 404.
  before_action { authorize [ :admin, Lead ], :update? }

  def update
    lead = policy_scope([ :admin, Lead ]).find(params[:lead_id])
    stage = params.expect(lead: [ :stage ])[:stage].presence_in(Lead::STAGES)

    if stage.nil?
      return_to_origin lead, alert: "Choose a stage from the list."
    elsif lead.archived?
      return_to_origin lead, alert: Lead::RESTORE_FIRST
    elsif stage == lead.stage
      return_to_origin lead, notice: "#{lead.contact_name} is already in #{stage.humanize}."
    elsif lead.converted?
      return_to_origin lead, alert: Lead::CONVERTED_STAYS_WON
    elsif stage == "lost"
      redirect_to new_admin_lead_loss_path(lead, **return_params)
    elsif lead.change_stage(stage, by: Current.user)
      return_to_origin lead, notice: "Moved #{lead.contact_name} to #{stage.humanize}."
    else
      return_to_origin lead, alert: lead.errors.full_messages.to_sentence
    end
  end
end
