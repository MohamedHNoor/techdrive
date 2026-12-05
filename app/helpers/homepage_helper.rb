# The fixed home page (public/pages/home): example projects for the hero's portal
# preview, the route track and an icon for each service card. The projects are
# illustrative and labelled as an example on the page; they describe no real
# client or result.
module HomepageHelper
  ROUTE_STOPS = %w[ Discover Design Build Launch ].freeze

  EXAMPLE_PROJECTS = [
    { id: "PRJ-0418", title: "Xero and CRM sync: approve the field mapping", status: "Waiting on you", tone: "attention", stage: 2 },
    { id: "PRJ-0412", title: "Booking website redesign", status: "Build · sprint 3 of 5", tone: "progress", stage: 2 },
    { id: "PRJ-0421", title: "Staff rostering app", status: "Design", tone: "neutral", stage: 1 },
    { id: "REQ-1207", title: "Gift cards at checkout", status: "Discover", tone: "muted", stage: 0 },
    { id: "PRJ-0398", title: "Customer portal, first release", status: "Launched", tone: "done", stage: 3 }
  ].freeze

  PHONE_PROJECTS = [
    { title: "Booking website redesign", status: "Build", stage: 2 },
    { title: "Staff rostering app", status: "Design", stage: 1 },
    { title: "Customer portal", status: "Launched", stage: 3 }
  ].freeze

  # Keywords in a service's slug pick its card icon; anything else gets the briefcase.
  SERVICE_ICONS = { /commerce|shop|store/ => "cart", /portal|dashboard/ => "layout", /api|integration/ => "link",
                    /maintenance|support|hosting/ => "lifebuoy", /saas|software|app/ => "code", /website|web/ => "browser" }.freeze

  def homepage_example_projects = EXAMPLE_PROJECTS
  def homepage_phone_projects = PHONE_PROJECTS

  # Four stops joined by lines, filled up to `stage` (0 Discover to 3 Launch).
  # The current stop is a ring; a launched project is filled to the end.
  def route_track(stage)
    parts = ROUTE_STOPS.each_index.flat_map do |index|
      stop = tag.span(class: [ "lp-track-stop", route_stop_state(index, stage) ])
      index.zero? ? [ stop ] : [ tag.span(class: [ "lp-track-line", ("is-done" if index <= stage) ]), stop ]
    end
    tag.span(safe_join(parts), class: "lp-track", role: "img",
                               aria: { label: "#{ROUTE_STOPS.fetch(stage)}, stage #{stage + 1} of #{ROUTE_STOPS.size}" })
  end

  def service_icon_name(service)
    SERVICE_ICONS.find { |pattern, _name| service.slug.match?(pattern) }&.last || "briefcase"
  end

  private
    def route_stop_state(index, stage)
      return "is-done" if index < stage || (index == stage && stage == ROUTE_STOPS.size - 1)

      "is-now" if index == stage
    end
end
