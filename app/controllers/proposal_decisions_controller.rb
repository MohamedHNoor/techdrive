# The recipient's accept or reject (OD-06 steps 4 to 6, feature 22c), posted
# from the review page under the same signed token, with the review page's
# rules: no sign-in, HTML only, and the same 404 page for any link or decision
# that can't go ahead. A decision closes the link, so the confirmation after it
# is shown once, from the flash, which holds no token.
class ProposalDecisionsController < ProposalReviewsController
  def show
    @decision = flash[:proposal_decision]
    render_unavailable unless @decision
  end

  def create
    token = params[:proposal_review_token]
    @proposal = Proposal.find_for_review(token)
    return render_unavailable unless @proposal

    decision = Crm::ProposalAcceptance.new(@proposal, decision_params)
    case decision.call
    when :accepted, :rejected
      flash[:proposal_decision] = { "decision" => decision.acceptance.decision, "number" => @proposal.number,
                                    "agency" => @proposal.snapshot["agency"]["name"] }
      redirect_to proposal_review_decision_path(token), status: :see_other
    when :invalid
      prepare_review(token, decision.acceptance)
      render "proposal_reviews/show", status: :unprocessable_content
    else
      render_unavailable
    end
  end

  private
    def decision_params
      params.expect(proposal_acceptance: %i[ decision signer_name signer_email terms_accepted reason snapshot_digest ])
    end
end
