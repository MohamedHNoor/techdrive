# My follow-ups (docs/authorization.md §3.1, Leads: follow-ups): the signed-in
# staff member's open follow-ups, soonest first, on current leads they can
# still open. Each is marked done through its lead, which comes back here.
class Admin::FollowUpsController < Admin::BaseController
  include Pagy::Method

  PER_PAGE = 25
  PAGE_FORMAT = /\A[1-9]\d{0,5}\z/

  # Checked before any lookup, so refused users always get 403, never 404.
  before_action { authorize [ :admin, FollowUp ] }

  # A stale link past the last page lands on the last page.
  rescue_from Pagy::RangeError do |error|
    redirect_to admin_follow_ups_path(page: error.pagy.last)
  end

  def index
    follow_ups = policy_scope([ :admin, FollowUp ]).pending.where(lead: Lead.current).includes(:lead).soonest_first
    @pagy, @follow_ups = pagy(:offset, follow_ups, limit: PER_PAGE, page: requested_page, raise_range_error: true)
  end

  private
    def requested_page
      page = params[:page]
      page.is_a?(String) && page.match?(PAGE_FORMAT) ? page.to_i : 1
    end
end
