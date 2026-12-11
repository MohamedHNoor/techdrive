require "rails_helper"

# Assignment and live notifications (feature 19b): a lead manager assigns a lead
# to a staff member, whose bell updates in their open tab without a reload.
RSpec.describe "Lead assignment", type: :system do
  include ActiveJob::TestHelper

  def bell = find("header #notification_bell")

  it "assigns a lead, rings the assignee's bell live, and shows them only their lead" do
    lead = create(:lead, contact_name: "Priya Patel")
    create(:lead, contact_name: "Someone Else")

    using_session(:sam) do
      sign_in_through_browser(world.staff_sam)
      visit admin_notifications_path
      expect(page).to have_css("h2", text: "No notifications yet")
      expect(bell["aria-label"]).to eq("Notifications")
    end

    sign_in_through_browser(world.staff_leads)
    visit admin_lead_path(lead)
    expect(page).to have_text("Unassigned")
    select "Sam Staff", from: "Assigned to"
    click_on "Assign"

    expect(page).to have_css(".toast [role=status]", text: "Assigned Priya Patel to Sam Staff.")
    expect(page).to have_text("Assigned to Sam Staff")
    expect(page).to have_css("ol[aria-label='Activity'] li", text: "Assigned to Sam Staff")
    expect(page).to have_select("Assigned to", selected: "Sam Staff")
    expect_wcag_clean

    perform_enqueued_jobs

    using_session(:sam) do
      # No reload: the bell is replaced over Sam's own stream.
      expect(page).to have_css("header #notification_bell[aria-label='Notifications, 1 unread'] .badge", text: "1")
      expect(page).to have_css("h2", text: "No notifications yet")

      bell.click
      expect(page).to have_css("ol[aria-label='Notifications'] li", count: 1)
      expect(page).to have_css("ol[aria-label='Notifications'] .badge", text: "Unread")
      expect_wcag_clean

      click_link "Lee Leads assigned you Priya Patel"
      expect(page).to have_css("h1", text: "Priya Patel")
      expect(page).to have_text("Assigned to Sam Staff")
      expect(page).to have_no_select("Assigned to")

      bell.click
      click_on "Mark as read: Lee Leads assigned you Priya Patel"

      expect(page).to have_css("header #notification_bell[aria-label='Notifications']")
      expect(page).to have_no_css("header #notification_bell .badge")
      expect(page).to have_no_css("ol[aria-label='Notifications'] .badge")
      expect(page).to have_css("a:focus", text: "Lee Leads assigned you Priya Patel")
      expect_wcag_clean

      visit admin_leads_path
      expect(page).to have_css("tbody tr", count: 1)
      expect(page).to have_link("Priya Patel")
      expect(page).to have_no_text("Someone Else")

      visit admin_leads_pipeline_path
      expect(page).to have_css("li[draggable='true']", count: 1, text: "Priya Patel")
      expect(page).to have_no_text("Someone Else")
    end
  end
end
