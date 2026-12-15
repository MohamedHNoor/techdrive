# The proposal recipient's review page (OD-06, feature 22b), reached from the
# signed link in the issued email. The token is the authorization: there is no
# sign-in, and every bad, expired or closed link gets the same 404 page, which
# never says which check failed. The page shows only the snapshot, the terms as issued.
class ProposalReviewsController < ApplicationController
  allow_unauthenticated_access
  layout "auth"
  # HTML only (F-52): a .json suffix or a JSON Accept header would otherwise
  # skip the 404 page for a bad link, or record a view it never showed.
  before_action { request.format = :html }

  def show
    @proposal = Proposal.find_for_review(params[:token])
    return render :unavailable, status: :not_found unless @proposal

    @proposal.record_first_view
    @snapshot = @proposal.snapshot
  end
end
