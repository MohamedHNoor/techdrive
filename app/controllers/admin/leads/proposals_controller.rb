# Drafting a proposal from a lead's page (docs/authorization.md §3.1, 21b).
# The draft is addressed to the lead's contact in the currency of the lead's
# country; both can be changed before saving.
class Admin::Leads::ProposalsController < Admin::BaseController
  include Admin::ProposalForm

  # Checked before any lookup, so staff without access always get 403, never 404.
  before_action { authorize [ :admin, Proposal ], :create? }
  before_action :set_lead
  # A save for an archived lead is refused by the model, with the same message.
  before_action :refuse_archived_lead, only: :new

  def new
    @proposal = Proposal.draft_for(@lead, created_by: Current.user)
    offer_blank_line(@proposal)
    render "admin/proposals/new"
  end

  def create
    @proposal = Proposal.draft_for(@lead, created_by: Current.user)
    @proposal.assign_attributes(proposal_params)

    if @proposal.save
      redirect_to admin_proposal_path(@proposal), notice: "Saved draft proposal."
    else
      offer_blank_line(@proposal)
      render "admin/proposals/new", status: :unprocessable_content
    end
  end

  private
    def set_lead
      @lead = policy_scope([ :admin, Lead ]).find(params[:lead_id])
    end

    def refuse_archived_lead
      redirect_to admin_lead_path(@lead), alert: Proposal::RESTORE_LEAD if @lead.archived?
    end
end
