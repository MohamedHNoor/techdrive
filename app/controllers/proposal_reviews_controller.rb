# The proposal recipient's review page (OD-06, feature 22b), reached from the
# signed link in the issued email. The token is the authorization: there is no
# sign-in, and every bad, expired or closed link gets the same 404 page, which
# never says which check failed. The page shows only the snapshot, the terms as
# issued, and ends with the forms to accept or reject them (feature 22c).
class ProposalReviewsController < ApplicationController
  allow_unauthenticated_access
  layout "auth"
  # HTML only (F-52): a .json suffix or a JSON Accept header would otherwise
  # skip the 404 page for a bad link, or record a view it never showed.
  before_action { request.format = :html }

  def show
    @proposal = Proposal.find_for_review(params[:token])
    return render_unavailable unless @proposal

    @proposal.record_first_view
    prepare_review(params[:token])
  end

  private
    def render_unavailable = render("proposal_reviews/unavailable", status: :not_found)

    # The page's snapshot and its accept and reject forms. Each form starts with
    # the recipient's name and email, which they may change (owner decision
    # 2026-12-16). A decision sent back with errors takes its form's place;
    # one with an unknown decision shows on the accept form.
    def prepare_review(token, submitted = nil)
      @token = token
      @snapshot = @proposal.snapshot
      recipient = @snapshot["recipient"]
      fresh = ->(decision) { ProposalAcceptance.new(decision:, signer_name: recipient["name"], signer_email: recipient["email"]) }
      @accept = submitted && !submitted.rejected? ? submitted : fresh.("accepted")
      @reject = submitted&.rejected? ? submitted : fresh.("rejected")
    end
end
