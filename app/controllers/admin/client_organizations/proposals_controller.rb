# The overview's Proposals tab (docs/authorization.md §3.1, 21b): the
# organisation's proposals, and drafting one. The draft starts in the
# organisation's default currency with no recipient.
class Admin::ClientOrganizations::ProposalsController < Admin::BaseController
  include Admin::ProposalForm

  # Checked before any lookup, so staff without access always get 403, never 404.
  before_action(only: :index) { authorize [ :admin, Proposal ], :index? }
  before_action(except: :index) { authorize [ :admin, Proposal ], :create? }
  before_action :set_organization
  # A save for an archived organisation is refused by the model, with the same message.
  before_action :refuse_archived_organization, only: :new

  def index
    @proposals = policy_scope([ :admin, Proposal ]).where(client_organization: @organization).newest_first.load
  end

  def new
    @proposal = Proposal.draft_for(@organization, created_by: Current.user)
    offer_blank_line(@proposal)
    render "admin/proposals/new"
  end

  def create
    @proposal = Proposal.draft_for(@organization, created_by: Current.user)
    @proposal.assign_attributes(proposal_params)

    if @proposal.save
      redirect_to admin_proposal_path(@proposal), notice: "Saved draft proposal."
    else
      offer_blank_line(@proposal)
      render "admin/proposals/new", status: :unprocessable_content
    end
  end

  private
    def set_organization
      @organization = policy_scope([ :admin, ClientOrganization ]).find(params[:client_organization_id])
    end

    def refuse_archived_organization
      redirect_to admin_client_organization_proposals_path(@organization), alert: Proposal::RESTORE_CLIENT if @organization.archived?
    end
end
