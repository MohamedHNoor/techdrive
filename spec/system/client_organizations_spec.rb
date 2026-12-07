require "rails_helper"

# The client organisation records journey (feature 17a), with axe on every screen.
RSpec.describe "Client organisations", type: :system do
  # Other system specs shrink the shared browser to phone width; the table needs desktop width.
  before { page.driver.browser.manage.window.resize_to(1400, 1400) }

  it "adds a client, edits it, archives it through the confirmation and restores it" do
    sign_in_through_browser(world.admin)

    within("nav") { click_link "Clients" }
    expect(page).to have_css("h1", text: "Clients")
    expect(page).to have_css("main h2", text: "No clients yet")
    expect_wcag_clean

    within("main") { click_link "Add client", match: :first }
    expect(page).to have_css("h1", text: "Add client")
    fill_in "Organisation name", with: "Harbour & Co."
    click_button "Choose a country"
    fill_in "Search countries", with: "zeal"
    find("[role=option]", text: "New Zealand").click
    expect(page).to have_button("New Zealand")
    fill_in "Billing email", with: "accounts@harbour.example"
    fill_in "City", with: "Auckland"
    fill_in "Internal notes", with: "Pays on the 20th"
    expect_wcag_clean
    click_button "Add client"

    expect(page).to have_css(".toast [role=status]", text: "Added Harbour & Co..")
    expect(page).to have_css("h1", text: "Harbour & Co.")
    within("main dl") do
      expect(page).to have_text("New Zealand").and have_text("NZD").and have_text("accounts@harbour.example")
      expect(page).to have_text("Pays on the 20th")
    end
    expect_wcag_clean

    within("nav[aria-label='Client sections']") { click_link "Contacts" }
    expect(page).to have_css("main h2", text: "No contacts yet")
    expect_wcag_clean

    click_link "Edit"
    fill_in "Phone", with: "+64 9 555 0100"
    select "Inactive", from: "Status"
    click_button "Save changes"
    expect(page).to have_css(".toast [role=status]", text: "Saved Harbour & Co..")
    expect(page).to have_css("main .badge", text: "Inactive")

    click_button "Archive"
    within("#confirm-dialog") do
      expect(page).to have_text("Archive Harbour & Co.? It moves to the archived list. Its contacts can still sign in to the portal.")
      click_button "Confirm"
    end
    expect(page).to have_css(".toast [role=status]", text: "Archived Harbour & Co..")
    expect(page).to have_button("Restore")

    click_link "Clients", match: :first
    expect(page).to have_css("main h2", text: "No clients yet")
    within("nav[aria-label='Client lists']") { click_link "Archived" }
    within("main table") { expect(page).to have_css("tbody tr", count: 1, text: /Harbour & Co\..*New Zealand.*NZD.*Archived/m) }
    expect_wcag_clean

    within("main table") { click_link "Harbour & Co." }
    click_button "Restore"
    expect(page).to have_css(".toast [role=status]", text: "Restored Harbour & Co..")
    expect(ClientOrganization.sole).to have_attributes(status: "active", archived_at: nil, phone: "+64 9 555 0100", country: "NZ")
  end
end
