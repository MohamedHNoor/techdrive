require "rails_helper"

RSpec.describe "App layout", type: :system do
  def resize_to(width, height)
    page.driver.browser.manage.window.resize_to(width, height)
  end

  def focused_label
    page.evaluate_script("document.activeElement.getAttribute('aria-label')")
  end

  let(:menu_button) { find("button[aria-label='Open navigation']") }

  context "on a phone" do
    before do
      sign_in_through_browser(create(:user, :admin))
      visit admin_root_path
      resize_to(375, 812)
    end

    it "opens the sidebar from the left with focus on its close button and closes on Escape" do
      menu_button.click

      expect(page).to have_css("#app-sidebar", visible: :visible)
      expect(menu_button["aria-expanded"]).to eq("true")
      expect(focused_label).to eq("Close navigation")
      # Wait for the slide-in to finish, then check it arrived at the left edge.
      sidebar_left = -> { page.evaluate_script("document.getElementById('app-sidebar').getBoundingClientRect().left") }
      Timeout.timeout(Capybara.default_max_wait_time) { sleep 0.05 until sidebar_left.call.zero? }
      expect(sidebar_left.call).to eq(0)

      page.send_keys(:escape)

      expect(page).to have_css("#app-sidebar", visible: :hidden)
      expect(menu_button["aria-expanded"]).to eq("false")
      expect(focused_label).to eq("Open navigation")
    end

    it "closes when the backdrop is tapped" do
      menu_button.click
      expect(page).to have_css("#app-sidebar", visible: :visible)

      # Tap the dimmed strip right of the sidebar, in viewport coordinates.
      page.driver.browser.action.move_to_location(360, 400).click.perform

      expect(page).to have_css("#app-sidebar", visible: :hidden)
    end
  end

  it "keeps the sidebar visible on desktop without a menu button, with the signed-in person at its foot" do
    sign_in_through_browser(create(:user, :admin, name: "Avery Admin"))
    visit admin_root_path
    resize_to(1280, 900)

    expect(page).to have_css("#app-sidebar", visible: :visible)
    expect(page).to have_css("#app-sidebar a.sidebar-link", text: "Dashboard")
    expect(page).to have_css("#app-sidebar a.sidebar-person[href='#{account_path}']", text: "Avery Admin")
    expect(page).to have_no_css("button[aria-label='Open navigation']", visible: :visible)
  end

  it "keeps the page dark across Turbo visits and swaps in the portal's light canvas on the body" do
    sign_in_through_browser(create(:user, :client))
    themes = -> { page.evaluate_script("[document.documentElement.dataset.theme, document.body.dataset.theme || null]") }
    expect(page).to have_current_path(client_root_path)
    expect(themes.call).to eq([ "techdrive-dark", "techdrive-portal" ])

    page.execute_script("Turbo.visit('#{root_path}')")
    expect(page).to have_css("h1", text: "Software built to keep you moving.")
    expect(themes.call).to eq([ "techdrive-dark", nil ])

    page.execute_script("Turbo.visit('#{client_root_path}')")
    expect(page).to have_css("body[data-theme='techdrive-portal'] #app-sidebar[data-theme='techdrive-dark']", visible: :all)
    expect(themes.call).to eq([ "techdrive-dark", "techdrive-portal" ])
    expect(page).to have_no_css("button[aria-label^='Switch to']", visible: :all)
  end

  context "moving between the app and the public site without a full page load" do
    # A marker on window survives a Turbo visit but not a full page load.
    def mark_page = page.execute_script("window.sameDocument = true")
    def same_document? = page.evaluate_script("window.sameDocument === true")

    def backgrounds
      page.evaluate_script("[document.documentElement, document.body].map(el => getComputedStyle(el).backgroundColor)")
    end

    it "styles the home page after following the admin logo" do
      sign_in_through_browser(create(:user, :admin))
      visit admin_root_path
      resize_to(1280, 900)
      mark_page

      find("#app-sidebar a[aria-label='TechDrive home']").click

      expect(page).to have_css("body.lp-site h1", text: "Software built to keep you moving.")
      expect(same_document?).to be(true)
      expect(backgrounds).to eq([ "rgb(245, 246, 248)", "rgb(245, 246, 248)" ])
      expect(page.evaluate_script("getComputedStyle(document.querySelector('.site-header')).backgroundColor")).to eq("rgb(10, 13, 18)")
    end

    it "drops the public styles on the sign-in page after following Sign in" do
      visit root_path
      resize_to(1280, 900)
      mark_page

      within(".site-header") { click_link "Sign in" }

      expect(page).to have_css("h1", text: "Welcome back")
      expect(same_document?).to be(true)
      expect(backgrounds.last).to eq("rgb(10, 13, 18)")
      expect(backgrounds.first).not_to eq("rgb(245, 246, 248)")
    end
  end

  context "collapsing the desktop sidebar" do
    before { sign_in_through_browser(create(:user, :admin)) }

    def sidebar_width
      page.evaluate_script("Math.round(document.getElementById('app-sidebar').getBoundingClientRect().width)")
    end

    def wait_for_width(width)
      Timeout.timeout(Capybara.default_max_wait_time) { sleep 0.05 until sidebar_width == width }
    end

    it "collapses to an icon rail, remembers it, and expands again" do
      visit admin_root_path
      resize_to(1280, 900)
      wait_for_width(248)

      click_button "Collapse sidebar"
      wait_for_width(72)
      expect(page).to have_button("Expand sidebar")
      expect(page).to have_css("#app-sidebar a.sidebar-link[title='Dashboard'] svg", visible: :visible)
      expect(page).to have_css("#app-sidebar .sidebar-avatar", visible: :visible)

      visit admin_root_path
      expect(sidebar_width).to eq(72)

      click_button "Expand sidebar"
      wait_for_width(248)
      expect(page).to have_css("#app-sidebar .sidebar-text", text: "Dashboard", visible: :visible)
    end

    it "keeps the phone drawer full width even when collapsed on desktop" do
      visit admin_root_path
      page.execute_script("document.cookie = 'sidebar=collapsed; path=/'")
      resize_to(375, 812)
      visit admin_root_path
      expect(page).to have_css(".app-shell.is-collapsed")

      menu_button.click

      expect(page).to have_css("#app-sidebar .sidebar-text", text: "Dashboard", visible: :visible)
      expect(page).to have_no_button("Expand sidebar", visible: :visible)
    end
  end
end
