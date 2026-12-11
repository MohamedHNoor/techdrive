# Every lead, whatever its source (docs/authorization.md §3.1, Leads): the list
# with search, filters and pagination (ADR-020), and a lead's detail page.
# The list shows current leads; ?status=archived shows archived ones (19a).
# Managers can also filter it by assignee (19b).
class Admin::LeadsController < Admin::BaseController
  include Pagy::Method

  PER_PAGE = 25
  SEARCH_LENGTH = 100
  PAGE_FORMAT = /\A[1-9]\d{0,5}\z/
  DATE_FORMAT = /\A\d{4}-\d{2}-\d{2}\z/

  # Checked before any lookup, so staff without access always get 403, never 404.
  before_action { authorize [ :admin, Lead ] }

  helper_method :view_params

  # A stale link past the last page lands on the last page, keeping the filters.
  rescue_from Pagy::RangeError do |error|
    redirect_to admin_leads_path(@filters.merge(view_params, page: error.pagy.last))
  end

  def index
    @archived = params[:status] == "archived"
    @assignees = User.assignable.pluck(:name, :id) if policy([ :admin, Lead ]).assign?
    @filters = read_filters
    leads = policy_scope([ :admin, Lead ]).includes(:assigned_to)
    @pagy, @leads = pagy(:offset, filtered(@archived ? leads.archived : leads.current).newest_first,
                         limit: PER_PAGE, page: requested_page, raise_range_error: true)
  end

  def show
    @lead = policy_scope([ :admin, Lead ]).find(params[:id])
    @activities = @lead.activity_timeline.load
    @note = LeadActivity.new(kind: "note")
  end

  private
    # Which list the links and the filter form stay on: the archived one, or the current one.
    def view_params = @archived ? { status: "archived" } : {}

    # Values that don't fit are ignored, not errors. `permit` drops arrays and
    # hashes, and NUL characters are removed because Postgres refuses them, so a
    # crafted query string can't reach the scopes.
    def read_filters
      given = params.permit(:q, :stage, :source, :from, :to, :assignee)
      { q: given[:q].to_s.delete("\0").strip.first(SEARCH_LENGTH).presence,
        stage: given[:stage].presence_in(Lead::STAGES),
        source: given[:source].presence_in(Lead::SOURCES),
        from: iso_date(given[:from]),
        to: iso_date(given[:to]),
        assignee: assignee(given[:assignee]) }.compact
    end

    # Managers only: "none" for unassigned leads, or the id of someone they can assign to.
    def assignee(value)
      value if @assignees && (value == "none" || @assignees.any? { |_name, id| id == value })
    end

    def filtered(leads)
      leads = leads.search(@filters[:q]) if @filters[:q]
      leads = leads.where(stage: @filters[:stage]) if @filters[:stage]
      leads = leads.where(source: @filters[:source]) if @filters[:source]
      leads = leads.received_from(Date.iso8601(@filters[:from])) if @filters[:from]
      leads = leads.received_until(Date.iso8601(@filters[:to])) if @filters[:to]
      leads = leads.where(assigned_to_id: (@filters[:assignee] unless @filters[:assignee] == "none")) if @filters[:assignee]
      leads
    end

    # Only YYYY-MM-DD: Date.iso8601 alone accepts years Postgres can't store
    # and raises ArgumentError for very long input.
    def iso_date(value)
      Date.iso8601(value).iso8601 if value.is_a?(String) && value.match?(DATE_FORMAT)
    rescue Date::Error
      nil
    end

    def requested_page
      page = params[:page]
      page.is_a?(String) && page.match?(PAGE_FORMAT) ? page.to_i : 1
    end
end
