# Issues a draft proposal (docs/authorization.md §3.1, feature 22a), for
# everyone who can draft one. The confirmation page lists anything to fix
# first; Crm::ProposalIssuance then numbers it, freezes its terms and has the
# PDF emailed to the recipient.
class Admin::Proposals::IssuesController < Admin::BaseController
  # Checked before any lookup, so staff without access always get 403, never 404.
  before_action { authorize [ :admin, Proposal ], :issue? }
  before_action :set_proposal
  before_action :return_unless_draft

  # The problems are worked out up front, so the page never offers an issue
  # that would be refused.
  def new
    @proposal.valid?(:issue)
  end

  def create
    issuance = Crm::ProposalIssuance.new(@proposal, actor: Current.user)
    case issuance.call
    when :issued
      redirect_to admin_proposal_path(@proposal), status: :see_other, notice: issued_notice(issuance.closed_original)
    when :already_issued
      redirect_to admin_proposal_path(@proposal), alert: already_issued, status: :see_other
    else
      render :new, status: :unprocessable_content
    end
  end

  private
    def set_proposal
      @proposal = policy_scope([ :admin, Proposal ]).preload(:lead, :client_organization, :proposal_items, :revision_of)
                                                    .find(params[:proposal_id])
    end

    def return_unless_draft
      redirect_to admin_proposal_path(@proposal), alert: already_issued, status: :see_other unless @proposal.draft?
    end

    def already_issued = "This proposal has already been issued as #{@proposal.number}."

    def issued_notice(closed_original)
      notice = "Issued #{@proposal.number}. The PDF will be emailed to #{@proposal.recipient_email}."
      closed_original ? "#{notice} #{closed_original.number} is now expired." : notice
    end
end
