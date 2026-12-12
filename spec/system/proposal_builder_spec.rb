require "rails_helper"

# The proposal builder (features 21b and 21c): drafting from a lead with the
# line-items controller adding and removing lines and previewing the totals,
# and the milestones controller doing the same for the payment schedule. The
# server then works out the real amounts for itself on save.
RSpec.describe "Proposal builder", type: :system do
  def lines = all("[data-line-items-target=list] > fieldset:not([hidden])")
  def focused_id = page.evaluate_script("document.activeElement.id")
  def preview(target) = find("[data-line-items-target=#{target}]")
  def totals = all("main dl div").to_h { [ it.find("dt").text, it.find("dd").text ] }

  def fill_line(line, description, quantity, unit_amount)
    within(line) do
      fill_in "Description", with: description
      fill_in "Quantity", with: quantity
      fill_in "Unit amount", with: unit_amount
    end
  end

  def milestones = all("[data-milestones-target=list] > fieldset:not([hidden])")
  def milestone_amounts = milestones.map { it.find("[data-milestone-field=amountPreview]").text }
  def schedule_summary = find("[data-milestones-target=summary]")

  def add_milestone(title, field, value)
    click_button "Add milestone"
    within(milestones.last) do
      fill_in "Title", with: title
      fill_in field, with: value
    end
  end

  it "drafts a proposal from a lead with a live totals preview, then removes a saved line" do
    lead = create(:lead, contact_name: "Jordan Lee", email: "jordan@example.test", country: "NZ")
    sign_in_through_browser(world.admin)
    visit admin_lead_path(lead)
    within("section[aria-labelledby=proposals]") { click_link "Draft proposal" }

    expect(page).to have_field("Recipient name", with: "Jordan Lee")
    expect(lines.size).to eq(1)
    expect_wcag_clean

    fill_in "Title", with: "Clinic booking system"
    select "Fixed price", from: "Billing model"
    fill_line(lines[0], "Design", "1", "100.03")
    expect(lines[0]).to have_css("[data-line-field=amount]", text: "NZD 100.03")

    click_button "Add line"
    expect(lines.size).to eq(2)
    expect(focused_id).to eq(lines[1].find_field("Description")[:id])
    expect(lines[1]).to have_css("legend", text: "Line 2")
    fill_line(lines[1], "Build", "1", "100.03")
    click_button "Add line"
    fill_line(lines[2], "Launch", "1", "100.03")
    fill_in "Tax rate (%)", with: "15"
    fill_in "Tax label", with: "GST"

    expect(preview("subtotal")).to have_text("NZD 300.09")
    expect(preview("taxName")).to have_text("GST (15%)")
    expect(preview("tax")).to have_text("NZD 45.00")
    expect(preview("total")).to have_text("NZD 345.09")

    within(lines[1]) { click_button "Remove line" }
    expect(lines.size).to eq(2)
    expect(focused_id).to eq(lines[1].find_field("Description")[:id])
    expect(lines.map { it.find("legend").text }).to eq([ "Line 1", "Line 2" ])
    expect(preview("total")).to have_text("NZD 230.06")

    select "USD", from: "Currency"
    expect(preview("total")).to have_text("USD 230.06")
    select "NZD", from: "Currency"

    click_button "Save draft"

    expect(page).to have_css(".toast [role=status]", text: "Saved draft proposal.")
    expect(page).to have_css("main h1", text: "Clinic booking system")
    expect(totals).to include("Subtotal" => "NZD 200.06", "GST (15%)" => "NZD 30.00", "Total" => "NZD 230.06")
    expect_wcag_clean
    proposal = Proposal.sole
    expect(proposal.proposal_items.map(&:description)).to eq(%w[ Design Launch ])

    click_link "Edit"
    expect(lines.size).to eq(2)
    within(lines[0]) { click_button "Remove line" }
    expect(lines.size).to eq(1)
    expect(preview("total")).to have_text("NZD 115.03")
    expect_wcag_clean
    click_button "Save draft"

    expect(page).to have_css(".toast [role=status]", text: "Saved Clinic booking system.")
    expect(totals).to include("Subtotal" => "NZD 100.03", "GST (15%)" => "NZD 15.00", "Total" => "NZD 115.03")
    expect(proposal.proposal_items.reload.map(&:description)).to eq(%w[ Launch ])
  end

  it "builds a milestone schedule with a live preview of its amounts, then shows it on the proposal" do
    sign_in_through_browser(world.admin)
    visit new_admin_lead_proposal_path(create(:lead, country: "NZ"))

    expect(page).to have_no_css("legend", text: "Milestones")
    fill_in "Title", with: "Clinic booking system"
    select "Fixed price", from: "Billing model"
    expect(page).to have_css("legend", text: "Milestones")

    fill_line(lines[0], "Design", "1", "100.03")
    2.times { click_button "Add line" }
    fill_line(lines[1], "Build", "1", "100.03")
    fill_line(lines[2], "Launch", "1", "100.03")
    fill_in "Tax rate (%)", with: "15"
    fill_in "Tax label", with: "GST"
    expect(preview("total")).to have_text("NZD 345.09")

    add_milestone("Deposit", "Percentage (%)", "30")
    expect(milestones.first).to have_css("legend", text: "Milestone 1")
    add_milestone("Build", "Percentage (%)", "40")
    expect(schedule_summary).to have_text("Percentages add up to 70% (100% needed).")
    add_milestone("Spare", "Percentage (%)", "5")
    add_milestone("Launch", "Percentage (%)", "30")
    expect(schedule_summary).to have_text("Percentages add up to 105% (100% needed).")

    within(milestones[2]) { click_button "Remove milestone" }
    expect(milestones.map { it.find("legend").text }).to eq([ "Milestone 1", "Milestone 2", "Milestone 3" ])
    expect(focused_id).to eq(milestones[2].find_field("Title")[:id])
    expect(schedule_summary).to have_text("Percentages add up to 100%.")
    # 345.09 x 30% = 103.527 and x 40% = 138.036; the last takes the remainder.
    expect(milestone_amounts).to eq([ "NZD 103.53", "NZD 138.04", "NZD 103.52" ])
    expect_wcag_clean

    select "Fixed amount", from: "Split by"
    within(milestones[0]) { fill_in "Amount", with: "100.00" }
    within(milestones[1]) { fill_in "Amount", with: "145.09" }
    within(milestones[2]) { fill_in "Amount", with: "100.00" }
    expect(schedule_summary).to have_text("Amounts add up to NZD 345.09. The total is NZD 345.09.")
    expect(milestones[0]).to have_no_field("Percentage (%)")
    expect_wcag_clean

    select "Percentage", from: "Split by"
    expect(milestone_amounts).to eq([ "NZD 103.53", "NZD 138.04", "NZD 103.52" ])

    select "Hourly", from: "Billing model"
    expect(page).to have_css("[data-milestones-target=hourlyNote]",
                             text: "Hourly proposals can't have milestones. Remove them, or choose another billing model.")
    select "Fixed price", from: "Billing model"
    expect(page).to have_no_css("[data-milestones-target=hourlyNote]")

    click_button "Save draft"

    expect(page).to have_css(".toast [role=status]", text: "Saved draft proposal.")
    within("section[aria-labelledby=milestones]") do
      expect(all("tbody tr").map { it.all("th, td").map(&:text) })
        .to eq([ [ "Deposit", "Not set", "30%", "NZD 103.53" ], [ "Build", "Not set", "40%", "NZD 138.04" ],
                 [ "Launch", "Not set", "30%", "NZD 103.52" ] ])
    end
    expect(Proposal.sole.proposal_milestones.sum(:amount_cents)).to eq(34_509)

    click_link "Edit"
    expect(milestone_amounts).to eq([ "NZD 103.53", "NZD 138.04", "NZD 103.52" ])
    expect(schedule_summary).to have_text("Percentages add up to 100%.")
  end

  it "previews a saved schedule after a full page load, whichever controller connects first (F-52)" do
    by_percentage = create(:proposal, items: [ { quantity: "1", unit_amount: "100.01" } ],
                                      milestones: [ { percentage: "50" }, { percentage: "50" } ])
    by_amount = create(:proposal, items: [ { quantity: "1", unit_amount: "100.00" } ], milestone_split: "amount",
                                  milestones: [ { amount: "40" }, { amount: "60" } ])
    sign_in_through_browser(world.admin)

    # `visit` loads the whole page, unlike the Turbo visit after clicking Edit.
    visit edit_admin_proposal_path(by_percentage)
    expect(page).to have_button("Add line").and have_button("Add milestone")
    expect(milestone_amounts).to eq([ "NZD 50.01", "NZD 50.00" ])
    expect(schedule_summary).to have_text("Percentages add up to 100%.")

    visit edit_admin_proposal_path(by_amount)
    expect(page).to have_button("Add line").and have_button("Add milestone")
    expect(schedule_summary).to have_text("Amounts add up to NZD 100.00. The total is NZD 100.00.")
  end

  it "moves focus to Add line when the last line is removed, and leaves out a line it can't read" do
    sign_in_through_browser(world.staff_leads)
    visit new_admin_lead_proposal_path(create(:lead))

    fill_line(lines[0], "Design", "1.005", "100")
    expect(lines[0]).to have_css("[data-line-field=amount]", text: "—")
    expect(preview("subtotal")).to have_text("NZD 0.00")

    fill_in "Tax rate (%)", with: "abc"
    expect(preview("total")).to have_text("—")

    within(lines[0]) { click_button "Remove line" }
    expect(lines).to be_empty
    expect(focused_id).to be_blank
    expect(page.evaluate_script("document.activeElement.textContent").strip).to eq("Add line")
  end
end
