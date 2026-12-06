require "rails_helper"

RSpec.describe "Components", type: :system do
  def console_errors
    page.driver.browser.logs.get(:browser).select { |entry| entry.level == "SEVERE" }.map(&:message)
  end

  def focused_text
    page.evaluate_script("document.activeElement.textContent.trim()")
  end

  describe "dropdown" do
    # No screen uses the dropdown yet, so each example places one on the dashboard.
    before do
      sign_in_through_browser(create(:user, :admin))
      visit admin_root_path
      inject_component(<<~ERB, id: "dropdown")
        <%= render "components/dropdown", label: "Actions", align: "start",
                   items: [ [ "Edit", "#dropdown" ], [ "Duplicate", "#dropdown" ], [ "Archive", "#dropdown" ] ] %>
      ERB
    end

    let(:summary) { find("#dropdown summary") }

    def open?
      page.evaluate_script("document.querySelector('#dropdown details').open")
    end

    it "opens from the keyboard and closes on Escape with focus back on the summary" do
      page.execute_script("document.querySelector('#dropdown summary').focus()")
      page.send_keys(:enter)

      expect(page).to have_link("Duplicate", visible: :visible)
      expect(open?).to be(true)

      page.send_keys(:escape)

      expect(page).to have_no_link("Duplicate", visible: :visible)
      expect(focused_text).to eq("Actions")
    end

    it "closes on a click outside" do
      summary.click
      expect(page).to have_link("Archive", visible: :visible)

      find("h1").click

      expect(page).to have_no_link("Archive", visible: :visible)
    end

    it "closes when an item is chosen" do
      # Keep Turbo from re-rendering the page, which would close it regardless.
      page.execute_script("document.addEventListener('click', (event) => event.target.closest('.dropdown-content a') && event.preventDefault(), true)")
      summary.click
      expect(open?).to be(true)
      click_link "Edit"

      Timeout.timeout(Capybara.default_max_wait_time) { sleep 0.05 while open? }
      expect(open?).to be(false)
    end
  end

  it "renders the admin dashboard in the dark theme without console errors" do
    # The person link sits in the desktop sidebar; earlier specs may leave the window at phone width.
    page.driver.browser.manage.window.resize_to(1400, 1400)
    sign_in_through_browser(create(:user, :admin, name: "Avery Admin"))
    page.driver.browser.logs.get(:browser)
    visit admin_root_path

    expect(page.evaluate_script("document.documentElement.dataset.theme")).to eq("techdrive-dark")
    expect(page).to have_css(".dash-stat", count: 4)
    expect(page).to have_link("Avery Admin", href: account_path)
    expect(page).to have_css("#app-sidebar .sidebar-person-detail", text: "Administrator")
    expect(console_errors).to be_empty
  end

  it "renders the portal on its light canvas with the sidebar kept dark" do
    sign_in_through_browser(create(:user, :client, name: "Jordan Lee"))
    expect(page).to have_current_path(client_root_path)
    page.driver.browser.logs.get(:browser)
    visit client_root_path

    expect(page).to have_css("h1", text: /\A(Morning|Afternoon|Evening), Jordan\z/)
    expect(page.evaluate_script("[document.body.dataset.theme, document.getElementById('app-sidebar').dataset.theme]"))
      .to eq([ "techdrive-portal", "techdrive-dark" ])
    expect(page.evaluate_script("[document.body, document.getElementById('app-sidebar')].map(el => getComputedStyle(el).backgroundColor)"))
      .to eq([ "rgb(245, 246, 248)", "rgb(10, 13, 18)" ])
    expect(console_errors).to be_empty
  end
end
