require "rails_helper"

# The proposal builder (feature 21b): drafting from a lead with the line-items
# controller adding and removing lines and previewing the totals, which the
# server then works out for itself on save.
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
