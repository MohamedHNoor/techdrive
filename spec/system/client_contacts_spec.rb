require "rails_helper"

# The client contact journey (feature 17b): an administrator invites a contact,
# changes their access, and the contact accepts and lands in the portal.
RSpec.describe "Client contacts", type: :system do
  include ActiveJob::TestHelper

  # Other system specs shrink the shared browser to phone width; the table needs desktop width.
  before { page.driver.browser.manage.window.resize_to(1400, 1400) }

  it "invites a contact who accepts, signs in and sees the organisation in the portal" do
    organization = world.acme
    sign_in_through_browser(world.admin)

    visit admin_client_organization_contacts_path(organization)
    expect(page).to have_css("main h2", text: "No contacts yet")
    within("main") { click_link "Invite contact" }

    expect(page).to have_css("h1", text: "Invite contact")
    expect_wcag_clean
    fill_in "Name", with: "Casey Client"
    fill_in "Email address", with: "casey@example.test"
    select "Collaborator", from: "Role"
    check "Billing contact"
    click_button "Send invitation"

    expect(page).to have_css(".toast [role=status]", text: "Invitation sent to casey@example.test.")
    within("main table") do
      expect(page).to have_css("tbody tr", count: 1, text: /Casey Client.*Collaborator.*Billing contact.*Invited/m)
    end

    within("main table") { click_link "Casey Client" }
    expect(page).to have_css("h1", text: "Casey Client")
    expect(page).to have_button("Resend invitation")
    expect_wcag_clean
    check "Approver"
    click_button "Save changes"
    expect(page).to have_css(".toast [role=status]", text: "Saved Casey Client.")
    within("main table") { expect(page).to have_text("Billing contact and Approver") }

    perform_enqueued_jobs
    mail = ActionMailer::Base.deliveries.reverse.find { it.subject == "You're invited to the TechDrive client portal" }
    link = mail.text_part.body.to_s[%r{http://\S+/invitations/\S+}]
    click_on "Sign out"
    visit URI(link).request_uri

    expect(page).to have_css("h1", text: "Welcome, Casey Client")
    fill_in "Password", with: "casey-password-1"
    fill_in "Repeat password", with: "casey-password-1"
    click_on "Set password"

    expect(page).to have_text("Your account is ready. Please sign in.")
    fill_in "Email address", with: "casey@example.test"
    fill_in "Password", with: "casey-password-1"
    click_on "Sign in"

    expect(page).to have_current_path(client_root_path)
    expect(page).to have_css("main", text: "Acme Ltd")
  end
end
