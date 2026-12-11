module IconHelper
  # Line icons from the approved prototypes (24px grid, stroked with currentColor).
  # The markup is a fixed internal constant, never user input.
  ICONS = {
    "home" => '<path d="M3 11l9-7 9 7v9a1 1 0 01-1 1h-5v-6H9v6H4a1 1 0 01-1-1z"/>',
    "inbox" => '<path d="M3 13l3-8h12l3 8v6H3zM3 13h5l1 2h6l1-2h5"/>',
    "funnel" => '<path d="M3 5h18l-7 8v6l-4 2v-8z"/>',
    "doc" => '<path d="M6 3h8l4 4v14H6zM14 3v4h4M9 12h6M9 16h6"/>',
    "users" => '<circle cx="9" cy="8" r="3"/><path d="M3 20c0-3.3 2.7-6 6-6s6 2.7 6 6M16 5a3 3 0 010 6M21 20c0-2.5-1.5-4.6-3.5-5.5"/>',
    "folder" => '<path d="M3 6h6l2 2h10v11H3z"/>',
    "briefcase" => '<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M9 7V4h6v3M3 13h18"/>',
    "check" => '<path d="M4 12l5 5L20 6"/>',
    "chat" => '<path d="M4 5h16v11H9l-5 4z"/>',
    "receipt" => '<path d="M6 3h12v18l-3-2-3 2-3-2-3 2zM9 8h6M9 12h6"/>',
    "card" => '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M3 10h18"/>',
    "team" => '<circle cx="12" cy="8" r="3.5"/><path d="M5 20c0-3.9 3.1-7 7-7s7 3.1 7 7"/>',
    "layout" => '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M3 9h18M9 9v11"/>',
    "chart" => '<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>',
    "cog" => '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9l2.1 2.1M17 17l2.1 2.1M4.9 19.1L7 17M17 7l2.1-2.1"/>',
    "building" => '<path d="M4 21V5l8-2v18M12 9h8v12M4 21h16M8 8h0M8 12h0M8 16h0M16 13h0M16 17h0"/>',
    "panel-left" => '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M9 4v16"/>',
    "info" => '<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h0"/>',
    "success" => '<circle cx="12" cy="12" r="9"/><path d="M8 12l3 3 5-6"/>',
    "warning" => '<path d="M12 3l10 18H2zM12 10v5M12 18h0"/>',
    "error" => '<circle cx="12" cy="12" r="9"/><path d="M9 9l6 6M15 9l-6 6"/>',
    "chevron-down" => '<path d="M6 9l6 6 6-6"/>',
    "browser" => '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M3 9h18M6.5 6.5h0M9 6.5h0"/>',
    "code" => '<path d="M8 8l-5 4 5 4M16 8l5 4-5 4M13.5 5l-3 14"/>',
    "cart" => '<path d="M3 4h2l2.4 11h10.2L20 7H6.2M9.5 20h0M17 20h0"/>',
    "link" => '<path d="M10 14a4.5 4.5 0 006.4 0l3-3a4.5 4.5 0 00-6.4-6.4l-1.1 1.1M14 10a4.5 4.5 0 00-6.4 0l-3 3a4.5 4.5 0 006.4 6.4l1.1-1.1"/>',
    "lifebuoy" => '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="3.5"/><path d="M5.6 5.6l3.9 3.9M14.5 14.5l3.9 3.9M18.4 5.6l-3.9 3.9M9.5 14.5l-3.9 3.9"/>',
    "close" => '<path d="M6 6l12 12M18 6L6 18"/>',
    "board" => '<rect x="3" y="4" width="5" height="16" rx="1"/><rect x="10" y="4" width="5" height="11" rx="1"/><rect x="17" y="4" width="4" height="13" rx="1"/>',
    "arrow-right" => '<path d="M5 12h14M13 6l6 6-6 6"/>',
    "bell" => '<path d="M6 16v-5a6 6 0 0112 0v5l2 2H4zM10 21h4"/>',
    "eye" => '<path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
    "eye-off" => '<path d="M3 3l18 18M10.6 5.1A10.8 10.8 0 0112 5c6.4 0 10 7 10 7a17.6 17.6 0 01-3.2 4.2M6.6 6.6C3.8 8.4 2 12 2 12s3.6 7 10 7a10 10 0 005.4-1.6M9.9 9.9a3 3 0 004.2 4.2"/>'
  }.freeze

  # Decorative inline SVG icon; the surrounding control carries the accessible name.
  def icon(name, css_class: "size-5")
    tag.svg(ICONS.fetch(name).html_safe, class: "shrink-0 #{css_class}", viewBox: "0 0 24 24", fill: "none",
            stroke: "currentColor", "stroke-width": 1.8, "stroke-linecap": "round", "stroke-linejoin": "round",
            "aria-hidden": "true", focusable: "false")
  end

  # Sidebar navigation link: icon plus label. The label stays in the accessible
  # name when the desktop sidebar is collapsed to icons; `title` shows it on hover.
  def sidebar_link_to(label, path, icon:, current: false)
    link_to path, class: "sidebar-link", title: label, aria: { current: (current ? "page" : nil) } do
      safe_join([ icon(icon, css_class: "size-[18px]"), tag.span(label, class: "sidebar-text") ])
    end
  end

  # A sidebar entry for a screen that isn't built yet: dimmed, tagged "Soon", and
  # not a link. The tag stays in the text read out when the rail is collapsed.
  def sidebar_soon_item(label, icon:)
    tag.span(class: "sidebar-link is-soon", title: "#{label} (coming soon)") do
      safe_join([ icon(icon, css_class: "size-[18px]"), tag.span(label, class: "sidebar-text"), tag.span("Soon", class: "sidebar-text sidebar-soon") ], " ")
    end
  end
end
