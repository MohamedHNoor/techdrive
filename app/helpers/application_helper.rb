module ApplicationHelper
  THEMES = { "light" => "nodeva-light", "dark" => "nodeva-dark" }.freeze

  # The daisyUI theme for <html data-theme>. The `theme` cookie (ADR-027) wins
  # when it holds a known value; anything else falls back to the layout default.
  def theme_name(default:)
    THEMES.fetch(cookies[:theme].to_s, default)
  end

  # The desktop app sidebar is collapsed to icons when the `sidebar` cookie says
  # so; rendered server-side so the page never jumps on load.
  def sidebar_collapsed?
    cookies[:sidebar] == "collapsed"
  end

  # Published header links (feature 11). The header and footer links load in
  # one query per request.
  def public_nav_links = public_navigation.fetch("header", [])
  def public_footer_links = public_navigation.fetch("footer", [])

  # A navigation link's stored URL, already checked by LinkUrlValidator. Links
  # to other tabs say so to screen readers; only site paths can be current.
  def public_link_to(link, **options)
    current = link.url.start_with?("/") && current_page?(link.url)
    options[:aria] = (options[:aria] || {}).merge(current: ("page" if current))
    options.merge!(target: "_blank", rel: "noopener noreferrer") if link.new_tab?

    link_to link.url, **options do
      safe_join([ link.label, (tag.span(" (opens in a new tab)", class: "sr-only") if link.new_tab?) ].compact)
    end
  end

  private
    def public_navigation
      @public_navigation ||= NavigationLink.published.ordered.group_by(&:location)
    end
end
