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
      visit dev_layout_preview_path("admin")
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

  it "keeps the sidebar visible on desktop without a menu button" do
    visit dev_layout_preview_path("admin")
    resize_to(1280, 900)

    expect(page).to have_css("#app-sidebar", visible: :visible)
    expect(page).to have_css("#app-sidebar a.sidebar-link", text: "Dashboard")
    expect(page).to have_no_css("button[aria-label='Open navigation']", visible: :visible)
  end

  it "switches theme from the top bar" do
    visit dev_layout_preview_path("admin")

    click_button "Switch to dark mode"

    expect(page.evaluate_script("document.documentElement.dataset.theme")).to eq("nodeva-dark")
    expect(page).to have_button("Switch to light mode")
  end

  it "applies each layout's default theme across Turbo visits" do
    visit dev_layout_preview_path("public")
    expect(page.evaluate_script("document.documentElement.dataset.theme")).to eq("nodeva-dark")

    page.execute_script("Turbo.visit('#{dev_layout_preview_path("admin")}')")
    expect(page).to have_css("aside#app-sidebar", visible: :all)
    expect(page.evaluate_script("document.documentElement.dataset.theme")).to eq("nodeva-light")

    page.execute_script("Turbo.visit('#{dev_layout_preview_path("public")}')")
    expect(page).to have_no_css("aside#app-sidebar", visible: :all)
    expect(page.evaluate_script("document.documentElement.dataset.theme")).to eq("nodeva-dark")
  end

  context "collapsing the desktop sidebar" do
    def sidebar_width
      page.evaluate_script("Math.round(document.getElementById('app-sidebar').getBoundingClientRect().width)")
    end

    def wait_for_width(width)
      Timeout.timeout(Capybara.default_max_wait_time) { sleep 0.05 until sidebar_width == width }
    end

    it "collapses to an icon rail, remembers it, and expands again" do
      visit dev_layout_preview_path("admin")
      resize_to(1280, 900)
      wait_for_width(248)

      click_button "Collapse sidebar"
      wait_for_width(72)
      expect(page).to have_button("Expand sidebar")
      expect(page).to have_css("#app-sidebar a.sidebar-link[title='Dashboard'] svg", visible: :visible)

      visit dev_layout_preview_path("admin")
      expect(sidebar_width).to eq(72)

      click_button "Expand sidebar"
      wait_for_width(248)
      expect(page).to have_css("#app-sidebar .sidebar-text", text: "Dashboard", visible: :visible)
    end

    it "keeps the phone drawer full width even when collapsed on desktop" do
      visit dev_layout_preview_path("admin")
      page.execute_script("document.cookie = 'sidebar=collapsed; path=/'")
      resize_to(375, 812)
      visit dev_layout_preview_path("admin")
      expect(page).to have_css(".app-shell.is-collapsed")

      menu_button.click

      expect(page).to have_css("#app-sidebar .sidebar-text", text: "Dashboard", visible: :visible)
      expect(page).to have_no_button("Expand sidebar", visible: :visible)
    end
  end
end
