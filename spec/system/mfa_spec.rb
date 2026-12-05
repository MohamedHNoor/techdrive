require "rails_helper"

RSpec.describe "Administrator sign-in code", type: :system do
  it "asks for the emailed code, then opens the admin area" do
    visit login_path
    fill_in "Email address", with: world.admin.email_address
    fill_in "Password", with: "correct-horse-battery"
    click_on "Sign in"

    expect(page).to have_css("h1", text: "Enter your sign-in code")
    expect(page).to have_text("We emailed a 6-digit code to admin@example.test.")

    fill_in "Verification code", with: "not-it"
    click_on "Verify"
    expect(page).to have_css("[role=alert]", text: "That code is incorrect. 4 attempts left.")

    fill_in "Verification code", with: last_mfa_code
    click_on "Verify"

    expect(page).to have_current_path(admin_root_path)
    expect(page).to have_css("h1", text: /\A(Morning|Afternoon|Evening), Avery\z/)
  end
end
