require "rails_helper"

# The lead pipeline (feature 19a): staff who manage leads move leads between
# stages by dragging a card or with the card's stage select.
RSpec.describe "Lead pipeline", type: :system do
  # Wide enough for all seven columns, so every drop target is on screen.
  before { page.driver.browser.manage.window.resize_to(2300, 1200) }

  def column(stage) = find("section[data-kanban-stage='#{stage}']")
  def card(name) = find("li[draggable='true']", text: name)
  def focused_id = page.evaluate_script("document.activeElement.id")

  it "moves a lead by dragging its card to another column" do
    lead = create(:lead, contact_name: "Priya Patel")
    sign_in_through_browser(world.staff_leads)
    visit admin_leads_pipeline_path

    card("Priya Patel").drag_to(column("contacted"), html5: true)

    expect(page).to have_css(".toast [role=status]", text: "Moved Priya Patel to Contacted.")
    within(column("contacted")) { expect(page).to have_link("Priya Patel") }
    within(column("new")) { expect(page).to have_text("No leads in this stage.") }
    expect(page).to have_css("#card_lead_#{lead.id}:focus")
    expect(lead.reload.stage).to eq("contacted")
  end

  it "does nothing when a card is dropped on its own column" do
    lead = create(:lead, contact_name: "Priya Patel")
    sign_in_through_browser(world.staff_leads)
    visit admin_leads_pipeline_path
    # A capturing listener sees every form submission before Turbo does.
    page.execute_script("window.submits = 0; document.addEventListener('submit', () => window.submits++, true)")

    card("Priya Patel").drag_to(column("new"), html5: true)

    expect(page.evaluate_script("window.submits")).to eq(0)
    expect(page).to have_no_css(".toast")
    expect(page).to have_no_css("section[data-kanban-over]")
    expect(lead.reload.stage).to eq("new")
  end

  it "moves a lead with the keyboard, through the card's stage select" do
    lead = create(:lead, contact_name: "Sam Smith")
    create(:lead, contact_name: "Priya Patel")
    sign_in_through_browser(world.staff_leads)
    visit admin_leads_pipeline_path

    within(card("Sam Smith")) do
      select "Qualified", from: "Stage"
      find_button("Move").send_keys(:enter)
    end

    expect(page).to have_css(".toast [role=status]", text: "Moved Sam Smith to Qualified.")
    within(column("qualified")) { expect(page).to have_link("Sam Smith") }
    expect(focused_id).to eq("card_lead_#{lead.id}")
    expect_wcag_clean
  end

  it "scrolls the board sideways on a narrow screen, not the whole page" do
    create(:lead, contact_name: "Priya Patel")
    sign_in_through_browser(world.staff_leads)

    page.current_window.resize_to(375, 812)
    visit admin_leads_pipeline_path

    expect(page).to have_css("section[data-kanban-stage]", count: Lead::STAGES.size)
    expect(page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")).to be(true)
    board = "document.querySelector('[data-controller~=\"kanban\"]')"
    expect(page.evaluate_script("#{board}.scrollWidth > #{board}.clientWidth")).to be(true)
  end

  it "marks a lead lost with a reason, then archives and restores it" do
    lead = create(:lead, contact_name: "Priya Patel", stage: "negotiation")
    sign_in_through_browser(world.staff_leads)
    visit admin_leads_pipeline_path

    card("Priya Patel").drag_to(column("lost"), html5: true)

    expect(page).to have_css("h1", text: "Mark Priya Patel as lost")
    expect_wcag_clean
    # Only spaces: the browser's own check accepts them, so the server's error is what shows.
    fill_in "Why was this lead lost?", with: "   "
    click_button "Mark as lost"
    expect(page).to have_css("[role=alert]", text: "Lost reason can't be blank")
    expect(page.evaluate_script("document.activeElement.getAttribute('role')")).to eq("alert")

    fill_in "Why was this lead lost?", with: "Chose another agency"
    click_button "Mark as lost"

    expect(page).to have_css(".toast [role=status]", text: "Marked Priya Patel as lost.")
    expect(page).to have_css("h1", text: "Pipeline")
    within(column("lost")) { expect(page).to have_link("Priya Patel") }
    expect(focused_id).to eq("card_lead_#{lead.id}")

    within(column("lost")) { click_link "Priya Patel" }
    expect(page).to have_text("Lost reason: Chose another agency")
    within("ol[aria-label='Activity']") do
      expect(page).to have_css("li:first-child", text: /Moved from Negotiation to Lost.*Lee Leads.*Chose another agency/m)
    end
    expect_wcag_clean

    click_button "Archive"
    within("#confirm-dialog") do
      expect(page).to have_text("Archive Priya Patel? The lead leaves the pipeline and the lead list.")
      click_button "Confirm"
    end
    expect(page).to have_css(".toast [role=status]", text: "Archived Priya Patel.")
    expect(page).to have_button("Restore")
    expect(page).to have_no_select("Stage")

    within("nav[aria-label='Breadcrumb']") { click_link "Leads" }
    expect(page).to have_css("main h2", text: "No current leads")
    within("nav[aria-label='Lead views']") { click_link "Pipeline" }
    expect(page).to have_css("h2", text: "No leads in the pipeline")
    within("nav[aria-label='Lead views']") { click_link "Archived" }
    expect(page).to have_css("h1", text: "Archived leads")
    within("main table") { click_link "Priya Patel" }

    click_button "Restore"
    expect(page).to have_css(".toast [role=status]", text: "Restored Priya Patel.")
    within("nav[aria-label='Breadcrumb']") { click_link "Leads" }
    within("main table") { expect(page).to have_link("Priya Patel") }
    expect(lead.reload).to have_attributes(stage: "lost", lost_reason: "Chose another agency", archived_at: nil)
  end
end
