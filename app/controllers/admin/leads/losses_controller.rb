# Marks a lead as lost, with the reason why (docs/authorization.md §3.1, Leads:
# stage change). Both ways of moving a lead to Lost, the pipeline and the
# lead's page, come here, because the reason is required.
class Admin::Leads::LossesController < Admin::BaseController
  include Admin::Leads::ReturnPath

  # Checked before any lookup, so refused users always get 403, never 404.
  before_action { authorize [ :admin, Lead ], :update? }
  before_action :set_lead
  before_action :return_unless_open

  def new
  end

  def create
    reason = params.expect(lead: [ :lost_reason ])[:lost_reason]

    if @lead.change_stage("lost", by: Current.user, lost_reason: reason)
      return_to_origin @lead, notice: "Marked #{@lead.contact_name} as lost."
    else
      render :new, status: :unprocessable_content
    end
  end

  private
    def set_lead
      @lead = policy_scope([ :admin, Lead ]).find(params[:lead_id])
    end

    def return_unless_open
      if @lead.archived?
        return_to_origin @lead, alert: Lead::RESTORE_FIRST
      elsif @lead.converted?
        return_to_origin @lead, alert: Lead::CONVERTED_STAYS_WON
      elsif @lead.stage_lost?
        return_to_origin @lead, notice: "#{@lead.contact_name} is already in Lost."
      end
    end
end
