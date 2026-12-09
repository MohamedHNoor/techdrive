require "rails_helper"

# The lead management journey (feature 18): staff who manage leads find a lead
# by search, filters and pages, open it, and add a note to its timeline.
RSpec.describe "Lead management", type: :system do
  # Other system specs shrink the shared browser to phone width; the table needs desktop width.
  before { page.driver.browser.manage.window.resize_to(1400, 1400) }

  def focused_role = page.evaluate_script("document.activeElement.getAttribute('role')")

  it "searches, filters and pages the list, then adds a note to a lead" do
    26.times { |n| create(:lead, contact_name: format("Qualified %02d", n + 1), stage: "qualified", created_at: (30 - n).minutes.ago) }
    create(:lead, contact_name: "Priya Patel", company_name: "Harbour Studio", created_at: 1.minute.ago)
    create(:lead, contact_name: "Sam Smith", company_name: "Elsewhere", created_at: 2.minutes.ago)

    sign_in_through_browser(world.staff_leads)
    within("#app-sidebar") { click_link "Leads" }

    expect(page).to have_css("h1", text: "Leads")
    expect(page).to have_text("Showing 1–25 of 28 leads")
    expect_wcag_clean

    fill_in "Search", with: "patel"
    click_button "Apply filters"
    expect(page).to have_text("Showing 1–1 of 1 lead")
    within("main table") { expect(page).to have_link("Priya Patel") }

    click_link "Clear filters"
    select "Qualified", from: "Stage"
    click_button "Apply filters"
    expect(page).to have_text("Showing 1–25 of 26 leads")
    within("main table") { expect(page).to have_link("Qualified 26") }

    within("nav[aria-label='Lead pages']") { click_link "Next" }
    expect(page).to have_text("Showing 26–26 of 26 leads")
    within("main table") { expect(page).to have_link("Qualified 01") }
    expect(page).to have_select("Stage", selected: "Qualified")
    within("nav[aria-label='Lead pages']") { click_link "Previous" }
    expect(page).to have_text("Showing 1–25 of 26 leads")

    select "Lost", from: "Stage"
    click_button "Apply filters"
    expect(page).to have_css("main h2", text: "No leads match these filters")
    expect_wcag_clean
    within("main") { click_link "Clear filters", match: :first }

    within("main table") { click_link "Priya Patel" }
    expect(page).to have_css("h1", text: "Priya Patel")
    expect(page).to have_css("main h3", text: "No activity yet")

    # Only spaces: the browser's own check accepts them, so the server's error is what shows.
    fill_in "Note", with: "   "
    click_button "Add note"
    expect(page).to have_css("[role=alert]", text: "Note can't be blank")
    expect(focused_role).to eq("alert")

    fill_in "Note", with: "Called back.\nThey want a quote by Friday."
    click_button "Add note"

    expect(page).to have_css(".toast [role=status]", text: "Note added.")
    within("ol[aria-label='Activity']") do
      expect(page).to have_css("li:first-child", text: /Note.*Lee Leads.*Called back\.\s+They want a quote by Friday\./m)
    end
    expect_wcag_clean
  end

  it "brings the Activity section into view and focus after adding a note, in a short window" do
    page.driver.browser.manage.window.resize_to(1400, 600)
    lead = create(:lead, contact_name: "Priya Patel", description: "A long brief.\n" * 20)
    sign_in_through_browser(world.staff_leads)

    visit admin_lead_path(lead)
    expect(page.evaluate_script("window.scrollY")).to eq(0)
    fill_in "Note", with: "Called back."
    click_button "Add note"

    expect(page).to have_css(".toast [role=status]", text: "Note added.")
    expect(page).to have_css("h2#activity:focus")
    top = page.evaluate_script("document.getElementById('activity').getBoundingClientRect().top")
    expect(top).to be_between(0, page.evaluate_script("window.innerHeight") / 2)
    expect(page.evaluate_script("window.scrollY")).to be > 0
    expect(page).to have_no_css("h2#activity[data-controller]")
  end
end
