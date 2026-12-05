require "rails_helper"

RSpec.describe "Staff management", type: :system do
  include ActiveJob::TestHelper

  # Other system specs shrink the shared browser to phone width; the sidebar needs desktop width.
  before { page.driver.browser.manage.window.resize_to(1400, 1400) }

  it "invites a staff member who accepts, signs in and sees no staff management" do
    sign_in_through_browser(world.admin)

    within("nav") { click_on "Team" }
    expect(page).to have_css("h1", text: "Team")
    click_on "Invite staff member"

    fill_in "Name", with: "Riley Staff"
    fill_in "Email address", with: "riley@example.test"
    fill_in "Job title", with: "Content editor"
    check "Manage content"
    click_on "Send invitation"

    expect(page).to have_text("Invitation sent to riley@example.test.")
    perform_enqueued_jobs
    expect(find("li", text: "Riley Staff")).to have_text("Invited").and have_text("Manage content")

    link = ActionMailer::Base.deliveries.last.text_part.body.to_s[%r{http://\S+/invitations/\S+}]
    click_on "Sign out"
    visit URI(link).request_uri

    expect(page).to have_css("h1", text: "Welcome, Riley Staff")
    fill_in "Password", with: "riley-password-1"
    fill_in "Repeat password", with: "riley-password-1"
    click_on "Set password"

    expect(page).to have_text("Your account is ready. Please sign in.")
    fill_in "Email address", with: "riley@example.test"
    fill_in "Password", with: "riley-password-1"
    click_on "Sign in"

    expect(page).to have_current_path(admin_root_path)
    expect(page).to have_css("h1", text: /\A(Morning|Afternoon|Evening), Riley\z/)
    within("nav") { expect(page).to have_no_link("Team") }
  end

  it "pre-ticks a role's usual permissions without clearing others" do
    sign_in_through_browser(world.admin)
    visit new_admin_staff_member_path

    check "Manage leads"
    select "Bookkeeper", from: "Role"

    expect(page).to have_checked_field("View finance")
    expect(page).to have_checked_field("Manage finance")
    expect(page).to have_checked_field("Manage leads")
    expect(page).to have_unchecked_field("Support access")

    select "Customer support", from: "Role"

    expect(page).to have_checked_field("Support access")
    expect(page).to have_checked_field("View finance")
  end
end
