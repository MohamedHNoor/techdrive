require "rails_helper"

# Follow-ups (feature 20): a staff member schedules a follow-up on their lead,
# finds it on My follow-ups and marks it done there.
RSpec.describe "Lead follow-ups", type: :system do
  def focused_role = page.evaluate_script("document.activeElement.getAttribute('role')")

  it "adds a follow-up to a lead, then marks it done from My follow-ups" do
    lead = create(:lead, contact_name: "Priya Patel", company_name: "Harbour Studio")
    lead.assign(world.staff_sam, by: world.admin)
    due = 2.days.from_now.change(hour: 9, min: 30)

    sign_in_through_browser(world.staff_sam)
    visit admin_lead_path(lead)
    expect(page).to have_css("main h3", text: "No follow-ups yet")
    expect(page).to have_no_select("Assignee")

    # The browser's own check stops an empty due time, so it is lifted to show the server's error.
    page.execute_script("document.getElementById('follow_up_due_at').removeAttribute('required')")
    click_button "Add follow-up"
    expect(page).to have_css("[role=alert]", text: "Due can't be blank")
    expect(find_field("Due")["aria-invalid"]).to eq("true")
    expect(focused_role).to eq("alert")
    expect_wcag_clean

    fill_in "Due", with: due
    fill_in "Follow-up note", with: "Send the revised quote"
    click_button "Add follow-up"

    expect(page).to have_css(".toast [role=status]", text: "Follow-up added for #{I18n.l(due, format: :long)}.")
    within("main ol[aria-label='Open follow-ups']") do
      expect(page).to have_text(I18n.l(due, format: :long))
      expect(page).to have_text("For Sam Staff")
      expect(page).to have_text("Send the revised quote")
    end

    within("#app-sidebar") { click_link "Follow-ups" }
    expect(page).to have_css("h1", text: "My follow-ups")
    within("main ol[aria-label='My follow-ups']") do
      expect(page).to have_link("Priya Patel")
      expect(page).to have_text("Send the revised quote")
    end
    expect_wcag_clean

    click_button "Mark done: Priya Patel, Send the revised quote"

    expect(page).to have_css(".toast [role=status]", text: "Follow-up marked done.")
    expect(page).to have_css("main h2", text: "No open follow-ups")
    expect(lead.follow_ups.sole).to have_attributes(completed_by: world.staff_sam, note: "Send the revised quote")

    click_link "Leads"
    click_link "Priya Patel"
    within("main ol[aria-label='Done follow-ups']") { expect(page).to have_text("Done by Sam Staff") }
  end
end
