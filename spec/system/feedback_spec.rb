require "rails_helper"

RSpec.describe "Feedback components", type: :system do
  # The styleguide is for administrators only.
  before { sign_in_through_browser(create(:user, :admin)) }

  def wait_until(&condition)
    Timeout.timeout(Capybara.default_max_wait_time) { sleep 0.05 until condition.call }
  end

  describe "toasts" do
    before { visit admin_styleguide_path(demo: "toasts") }

    let(:notice) { find(".toast [role=status]") }
    let(:alert) { find(".toast [role=alert]") }

    # Shorten the notice's delay; changing the value restarts its timer.
    def shorten_notice_delay(ms)
      page.execute_script("document.querySelector('.toast [role=status]').dataset.toastDelayValue = '#{ms}'")
    end

    it "dismisses the notice on its own but keeps the alert" do
      expect(alert).to have_text("something went wrong")
      shorten_notice_delay(300)

      expect(page).to have_no_css(".toast [role=status]", wait: 3)
      sleep 0.5
      expect(page).to have_css(".toast [role=alert]")
    end

    it "removes a toast when Dismiss is pressed" do
      within(".toast [role=alert]") { click_button "Dismiss" }

      expect(page).to have_no_css(".toast [role=alert]")
    end

    it "keeps the notice while it is hovered" do
      notice.hover
      shorten_notice_delay(300)
      sleep 0.8

      expect(page).to have_css(".toast [role=status]")

      find("#cards > h2").hover
      expect(page).to have_no_css(".toast [role=status]", wait: 3)
    end
  end

  describe "modal" do
    before { visit admin_styleguide_path(anchor: "modal") }

    let(:trigger) { find_button("Open modal") }

    def dialog_open?
      page.evaluate_script("document.getElementById('sample-modal').open")
    end

    def focus_in_dialog?
      page.evaluate_script("document.getElementById('sample-modal').contains(document.activeElement)")
    end

    def focused_text
      page.evaluate_script("document.activeElement.textContent.trim()")
    end

    it "opens with focus inside and closes on Escape with focus back on the trigger" do
      trigger.click

      expect(page).to have_css("#sample-modal[open]", text: "Project kickoff")
      expect(focus_in_dialog?).to be(true)

      page.send_keys(:escape)

      wait_until { !dialog_open? }
      expect(focused_text).to eq("Open modal")
    end

    it "closes from the Close button, the body button and the backdrop" do
      trigger.click
      within("#sample-modal") { click_button "Close" }
      wait_until { !dialog_open? }
      expect(focused_text).to eq("Open modal")

      trigger.click
      within("#sample-modal") { click_button "Got it" }
      wait_until { !dialog_open? }

      trigger.click
      page.driver.browser.action.move_to_location(10, 10).click.perform
      wait_until { !dialog_open? }
      expect(focused_text).to eq("Open modal")
    end

    it "keeps Tab inside the dialog while it is open" do
      trigger.click

      6.times do
        page.send_keys(:tab)
        inside_or_body = page.evaluate_script(<<~JS)
          document.getElementById('sample-modal').contains(document.activeElement) || document.activeElement === document.body
        JS
        expect(inside_or_body).to be(true)
      end
    end
  end

  describe "confirm dialog" do
    before do
      visit admin_styleguide_path(anchor: "confirm-dialog-demo")
      page.execute_script("window.confirmCalls = 0; window.confirm = () => { window.confirmCalls++; return true }")
    end

    let(:trigger) { find_button("Archive project") }

    def dialog_open?
      page.evaluate_script("document.getElementById('confirm-dialog').open")
    end

    def focused_text
      page.evaluate_script("document.activeElement.textContent.trim()")
    end

    after do
      expect(page.evaluate_script("window.confirmCalls ?? 0")).to eq(0)
    end

    it "asks with the message and label, focusing Cancel, then submits on Confirm" do
      trigger.click

      within("#confirm-dialog") do
        expect(page).to have_text("Archive the Harbour Bakery project?")
        expect(page).to have_button("Archive")
      end
      expect(focused_text).to eq("Cancel")

      within("#confirm-dialog") { click_button "Archive" }

      expect(page).to have_css(".toast [role=status]", text: "Action confirmed.")
    end

    it "does nothing on Cancel or Escape and returns focus to the trigger" do
      trigger.click
      within("#confirm-dialog") { click_button "Cancel" }
      wait_until { !dialog_open? }
      expect(focused_text).to eq("Archive project")

      trigger.click
      wait_until { dialog_open? }
      page.send_keys(:escape)
      wait_until { !dialog_open? }
      expect(focused_text).to eq("Archive project")

      sleep 0.3
      expect(page).to have_no_css(".toast")
      expect(page).to have_current_path(admin_styleguide_path)
    end

    it "shows the message as text" do
      page.execute_script("document.querySelector('form[data-turbo-confirm]').dataset.turboConfirm = '<b>Bold</b> archive?'")

      trigger.click

      expect(page).to have_css("#confirm-dialog-message", exact_text: "<b>Bold</b> archive?")
      expect(page).to have_no_css("#confirm-dialog-message b")
    end
  end
end
