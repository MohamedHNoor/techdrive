require "rails_helper"

# Converting a Won lead into a client (feature 23): the form starts from the
# lead, a mistake is shown on its field, and the conversion lands on the new
# organisation with the contact invited. The lead then shows what it became,
# and the dashboard's recent activity names it.
RSpec.describe "Lead conversion", type: :system do
  it "converts a Won lead into a new organisation with its contact invited" do
    lead = create(:lead, :won, contact_name: "Aroha Ngata", email: "aroha@harbour.test", company_name: "Harbour Clinics", country: "NZ")
    sign_in_through_browser(world.staff_leads)

    visit admin_lead_path(lead)
    expect_wcag_clean
    click_link "Convert to client"

    expect(page).to have_css("h1", text: "Convert Aroha Ngata to a client")
    expect(page).to have_field("Organisation name", with: "Harbour Clinics")
    expect(page).to have_checked_field("New organisation")
    expect_wcag_clean
    fill_in "Organisation name", with: ""
    click_button "Convert to client"

    expect(page).to have_css("[role=alert]", text: "Organisation name can't be blank")
    expect(page).to have_field("Organisation name", with: "")
    expect(page).to have_field("Contact email", with: "aroha@harbour.test")
    expect_wcag_clean
    fill_in "Organisation name", with: "Harbour Clinics Ltd"
    click_button "Convert to client"

    expect(page).to have_text("Converted Aroha Ngata into Harbour Clinics Ltd. Invitation sent to aroha@harbour.test.")
    expect(page).to have_css("h1", text: "Harbour Clinics Ltd")
    expect_wcag_clean
    click_link "Contacts"

    expect(page).to have_css("table tbody tr", text: "Aroha Ngata")
    expect(page).to have_css("table tbody tr .badge", text: "Invited")
    expect_wcag_clean

    visit admin_lead_path(lead)
    expect(page).to have_text("Converted to Harbour Clinics Ltd on #{I18n.l(Date.current, format: :long)} by Lee Leads")
    expect(page).to have_link("Harbour Clinics Ltd")
    expect(page).to have_no_button("Change stage")
    expect(page).to have_no_link("Convert to client")
    expect(page).to have_css("ol[aria-label=Activity] > li", text: "Converted to Harbour Clinics Ltd")
    expect_wcag_clean

    visit admin_root_path
    within("ol[aria-label='Recent activity']") do
      expect(page).to have_css("li:first-child", text: "Aroha Ngata Converted to Harbour Clinics Ltd Lee Leads", normalize_ws: true)
      expect(page).to have_link("Aroha Ngata", href: admin_lead_path(lead))
    end
    # The entry uses the panel's width: it starts beside its icon at the list's left edge (the old classes
    # left an empty half-width column first), and the icon sits at its top rather than centred.
    list, icon, entry = page.evaluate_script(<<~JS)
      (() => {
        const item = document.querySelector("ol[aria-label='Recent activity'] > li");
        return [ item.parentElement, item.querySelector(".timeline-middle"), item.querySelector(".timeline-end") ]
          .map((element) => { const box = element.getBoundingClientRect(); return { left: box.left, top: box.top }; });
      })()
    JS
    expect(entry["left"] - list["left"]).to be < 48
    expect(icon["top"] - entry["top"]).to be < 8
    expect_wcag_clean
  end
end
