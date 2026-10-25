require "rails_helper"

RSpec.describe "Authentication", type: :system do
  let!(:user) { create(:user, email_address: "ana@example.test") }

  it "signs in with email and password, then signs out" do
    visit root_path
    click_on "Sign in"

    fill_in "Email address", with: "ana@example.test"
    fill_in "Password", with: "correct-horse-battery"
    click_on "Sign in"

    expect(page).to have_current_path(root_path)
    expect(page).to have_button("Sign out")

    click_on "Sign out"

    expect(page).to have_current_path(login_path)
    expect(page).to have_text("You have signed out.")
  end

  it "takes staff to the admin dashboard" do
    sign_in_through_browser(create(:user, :staff, name: "Sam Staff"))

    expect(page).to have_current_path(admin_root_path)
    expect(page).to have_css("h1", text: "Welcome, Sam Staff")
  end

  it "shows one generic error for a wrong password" do
    visit login_path

    fill_in "Email address", with: "ana@example.test"
    fill_in "Password", with: "wrong-password"
    click_on "Sign in"

    expect(page).to have_css("[role=alert]", text: "Try another email address or password.")
    expect(page).to have_field("Email address", with: "ana@example.test")
    expect(page).to have_field("Password", with: "")

    # Chrome logs the expected 422 as a console error; read the log so it does
    # not leak into a later example's console check.
    page.driver.browser.logs.get(:browser)
  end
end
