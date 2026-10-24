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

  # Public navigation until the CMS navigation links arrive (feature 11).
  def public_nav_links
    [ [ "Home", root_path ] ]
  end
end
