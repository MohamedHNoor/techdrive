require "rails_helper"

RSpec.describe "Components", type: :system do
  # The styleguide is for administrators only.
  before { sign_in_through_browser(create(:user, :admin)) }

  def console_errors
    page.driver.browser.logs.get(:browser).select { |entry| entry.level == "SEVERE" }.map(&:message)
  end

  def focused_text
    page.evaluate_script("document.activeElement.textContent.trim()")
  end

  describe "dropdown" do
    let(:summary) { find("#dropdown summary") }

    before { visit admin_styleguide_path }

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

  it "renders the styleguide in both themes without console errors" do
    visit admin_styleguide_path
    expect(page.evaluate_script("document.documentElement.dataset.theme")).to eq("nodeva-light")
    expect(page).to have_css("section#loading [role='status']", count: 3)

    click_button "Switch to dark mode"

    expect(page.evaluate_script("document.documentElement.dataset.theme")).to eq("nodeva-dark")
    expect(page).to have_css("section#alerts [role='alert']", text: "Something went wrong")
    expect(console_errors).to be_empty
  end
end
