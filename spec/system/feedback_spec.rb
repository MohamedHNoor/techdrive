require "rails_helper"

RSpec.describe "Feedback components", type: :system do
  before { sign_in_through_browser(create(:user, :admin)) }

  def wait_until(&condition)
    Timeout.timeout(Capybara.default_max_wait_time) { sleep 0.05 until condition.call }
  end

  describe "toasts" do
    it "shows a saved change as a notice" do
      visit admin_settings_path
      click_button "Save settings"

      expect(page).to have_css(".toast [role=status]", text: "Settings saved.")
    end

    context "with a notice and an alert at once" do
      # The flash renders both into one container; these examples place the pair on the dashboard.
      before do
        visit admin_root_path
        inject_component(<<~ERB, id: "toasts")
          <div class="toast toast-top toast-end top-18 z-25">
            <%= render "components/toast", message: "Changes saved.", type: "notice" %>
            <%= render "components/toast", message: "Sorry, something went wrong.", type: "alert" %>
          </div>
        ERB
      end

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

        find("h1").hover
        expect(page).to have_no_css(".toast [role=status]", wait: 3)
      end
    end
  end

  describe "modal" do
    # No screen uses the modal yet, so each example places one on the dashboard.
    before do
      visit admin_root_path
      inject_component(<<~ERB, id: "modal")
        <%= render "components/modal", id: "sample-modal", title: "Project kickoff", trigger_label: "Open modal" do %>
          <p>The kickoff call is booked for Monday at 10am.</p>
          <div class="modal-action">
            <%= render "components/button", label: "Got it", data: { action: "modal#close" } %>
          </div>
        <% end %>
      ERB
    end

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
    let!(:riley) { create(:user, :staff, name: "Riley Staff") }

    before do
      visit edit_admin_staff_member_path(riley.staff_membership)
      page.execute_script("window.confirmCalls = 0; window.confirm = () => { window.confirmCalls++; return true }")
    end

    let(:trigger) { find_button("Deactivate") }

    def dialog_open?
      page.evaluate_script("document.getElementById('confirm-dialog').open")
    end

    def focused_text
      page.evaluate_script("document.activeElement.textContent.trim()")
    end

    after do
      expect(page.evaluate_script("window.confirmCalls ?? 0")).to eq(0)
    end

    it "asks with the message, focusing Cancel, then deactivates on Confirm" do
      trigger.click

      within("#confirm-dialog") do
        expect(page).to have_text("Deactivate Riley Staff? They will be signed out everywhere")
        expect(page).to have_button("Confirm")
      end
      expect(focused_text).to eq("Cancel")

      within("#confirm-dialog") { click_button "Confirm" }

      expect(page).to have_css(".toast [role=status]", text: "Riley Staff is deactivated and signed out everywhere.")
      expect(riley.reload).to be_deactivated
    end

    it "does nothing on Cancel or Escape and returns focus to the trigger" do
      trigger.click
      within("#confirm-dialog") { click_button "Cancel" }
      wait_until { !dialog_open? }
      expect(focused_text).to eq("Deactivate")

      trigger.click
      wait_until { dialog_open? }
      page.send_keys(:escape)
      wait_until { !dialog_open? }
      expect(focused_text).to eq("Deactivate")

      sleep 0.3
      expect(page).to have_no_css(".toast")
      expect(page).to have_current_path(edit_admin_staff_member_path(riley.staff_membership))
      expect(riley.reload).not_to be_deactivated
    end

    it "shows the message as text" do
      page.execute_script("document.querySelector('form[data-turbo-confirm]').dataset.turboConfirm = '<b>Bold</b> deactivate?'")

      trigger.click

      expect(page).to have_css("#confirm-dialog-message", exact_text: "<b>Bold</b> deactivate?")
      expect(page).to have_no_css("#confirm-dialog-message b")
    end
  end
end
