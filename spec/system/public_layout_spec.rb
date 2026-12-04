require "rails_helper"

RSpec.describe "Public layout", type: :system do
  # The header shows published navigation links (feature 11).
  before { create(:navigation_link, label: "Home", url: "/", status: "published") }

  def theme
    page.evaluate_script("document.documentElement.dataset.theme")
  end

  def resize_to(width, height)
    page.driver.browser.manage.window.resize_to(width, height)
  end

  it "renders light with a paper hero, a tinted footer and no theme toggle" do
    home = create(:page, slug: "home", status: "published")
    create(:page_section, page: home, kind: "hero", heading: "Built around your business", status: "published")
    surface_colors = lambda do
      page.evaluate_script(<<~JS)
        ['body', '.lp-hero', 'footer'].map(selector => getComputedStyle(document.querySelector(selector)).backgroundColor)
      JS
    end

    visit root_path
    expect(theme).to eq("nodeva-dark")
    expect(page).to have_no_button("Switch to light mode")
    expect(surface_colors.call).to eq([ "oklch(0.986 0.005 250)", "oklch(0.986 0.005 250)", "oklch(0.962 0.008 252)" ])
  end

  context "on a phone" do
    before do
      visit root_path
      resize_to(375, 812)
    end

    let(:menu_button) { find("button[aria-controls='public-drawer']") }
    let(:drawer) { find("#public-drawer", visible: :all) }

    def focused_label
      page.evaluate_script("document.activeElement.getAttribute('aria-label') || document.activeElement.textContent.trim()")
    end

    it "opens the drawer with focus on the close button and closes on Escape" do
      menu_button.click

      expect(menu_button["aria-expanded"]).to eq("true")
      expect(page).to have_css("#public-drawer", visible: :visible)
      expect(focused_label).to eq("Close menu")

      page.send_keys(:escape)

      expect(menu_button["aria-expanded"]).to eq("false")
      expect(page).to have_css("#public-drawer", visible: :hidden)
      expect(focused_label).to eq("Menu")
    end

    it "closes when the backdrop is tapped" do
      menu_button.click
      expect(page).to have_css("#public-drawer", visible: :visible)

      # Tap the dimmed strip left of the panel, in viewport coordinates.
      page.driver.browser.action.move_to_location(15, 400).click.perform

      expect(page).to have_css("#public-drawer", visible: :hidden)
      expect(menu_button["aria-expanded"]).to eq("false")
    end

    it "closes without re-rendering when the link for the current page is tapped" do
      # Turbo replaces <main> on any visit, so a marker on it survives only if no visit happened.
      page.execute_script("document.getElementById('main').dataset.marker = 'kept'")
      menu_button.click
      within("#public-drawer") { click_link "Home" }

      expect(page).to have_css("#public-drawer", visible: :hidden)
      expect(page).to have_css("main#main[data-marker='kept']")
    end
  end

  it "shows the header navigation on desktop without a menu button" do
    visit root_path
    resize_to(1280, 900)

    expect(page).to have_css("nav[aria-label='Primary'] a", text: "Home", visible: :visible)
    expect(page).to have_no_css("button[aria-controls='public-drawer']", visible: :visible)
  end

  it "focuses the skip link first" do
    visit root_path

    page.send_keys(:tab)

    expect(page.evaluate_script("document.activeElement.textContent.trim()")).to eq("Skip to content")
  end

  context "when scrolling" do
    def add_tall_content(html = "")
      page.execute_script(<<~JS, html)
        document.getElementById("main").insertAdjacentHTML("beforeend", `<div style="height: 3000px"></div>${arguments[0]}`)
      JS
    end

    def scroll_y
      page.evaluate_script("window.scrollY")
    end

    it "gives the header a shadow once the page leaves the top" do
      visit root_path
      add_tall_content

      page.execute_script("window.scrollTo(0, 300)")
      expect(page).to have_css("header.site-header.is-scrolled")

      page.execute_script("window.scrollTo(0, 0)")
      expect(page).to have_no_css("header.site-header.is-scrolled")
    end

    it "glides to in-page anchors and focuses the target" do
      visit root_path
      page.execute_script(<<~JS)
        document.getElementById("main").insertAdjacentHTML("afterbegin", '<a href="#far-away">Jump down</a>')
      JS
      add_tall_content('<section id="far-away" tabindex="-1">Far away</section>')

      click_link "Jump down"

      expect(page).to have_current_path(/#far-away\z/, url: true)
      expect(page).to have_css("#far-away:focus")
      # The smooth scroll takes a moment; wait for it to arrive.
      Timeout.timeout(Capybara.default_max_wait_time) { sleep 0.05 until scroll_y > 2000 }
      expect(scroll_y).to be > 2000
    end

    it "reveals off-screen content as it scrolls into view" do
      visit root_path
      add_tall_content('<div id="probe" data-controller="reveal">Revealed later</div>')

      expect(page).to have_css("#probe.reveal-pending", visible: :all)
      expect(page).to have_no_css("#probe.is-revealed", visible: :all)

      page.execute_script("document.getElementById('probe').scrollIntoView()")

      expect(page).to have_css("#probe.is-revealed")
    end
  end
end
