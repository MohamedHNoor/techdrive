module ApplicationHelper
  # The desktop app sidebar is collapsed to icons when the `sidebar` cookie says
  # so; rendered server-side so the page never jumps on load.
  def sidebar_collapsed?
    cookies[:sidebar] == "collapsed"
  end

  # Published header links (feature 11), loaded in one query per request.
  def public_nav_links
    @public_nav_links ||= NavigationLink.for_location("header").to_a
  end

  # Published legal pages (title and slug) for the public footer, in one query.
  # Draft legal pages stay out, so the footer never links to a missing page.
  def public_legal_pages
    @public_legal_pages ||= Page.published.where(slug: %w[ privacy terms ]).order(:slug).pluck(:title, :slug)
  end

  def public_content_link_to(label, url, **options)
    return unless LinkUrlValidator.valid?(url)

    link_to(label, url, **options)
  end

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
end
