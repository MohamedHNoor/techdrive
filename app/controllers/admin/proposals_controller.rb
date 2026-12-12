# Proposals (docs/authorization.md §3.1, feature 21b): every proposal, newest
# first and paginated (ADR-020), a proposal's preview page, and editing a
# draft. Drafts are started from a lead's page or an organisation's Proposals tab.
class Admin::ProposalsController < Admin::BaseController
  include Pagy::Method
  include Admin::ProposalForm

  PER_PAGE = 25
  PAGE_FORMAT = /\A[1-9]\d{0,5}\z/

  # Checked before any lookup, so staff without access always get 403, never 404.
  before_action { authorize [ :admin, Proposal ] }

  # A stale link past the last page lands on the last page.
  rescue_from Pagy::RangeError do |error|
    redirect_to admin_proposals_path(page: error.pagy.last)
  end

  def index
    proposals = policy_scope([ :admin, Proposal ]).preload(:lead, :client_organization).newest_first
    @pagy, @proposals = pagy(:offset, proposals, limit: PER_PAGE, page: requested_page, raise_range_error: true)
  end

  def show
    @proposal = policy_scope([ :admin, Proposal ]).preload(:lead, :client_organization, :proposal_items, :proposal_milestones)
                                                  .find(params[:id])
  end

  def edit
    @proposal = find_proposal
    offer_blank_line(@proposal)
  end

  # Under a row lock (Proposal#update_draft). A line id from another proposal
  # is not found among this one's lines, which answers 404.
  def update
    @proposal = find_proposal

    if @proposal.update_draft(proposal_params)
      redirect_to admin_proposal_path(@proposal), notice: "Saved #{@proposal.title}.", status: :see_other
    else
      offer_blank_line(@proposal)
      render :edit, status: :unprocessable_content
    end
  end

  private
    def find_proposal = policy_scope([ :admin, Proposal ]).preload(:lead, :client_organization).find(params[:id])

    def requested_page
      page = params[:page]
      page.is_a?(String) && page.match?(PAGE_FORMAT) ? page.to_i : 1
    end
end
