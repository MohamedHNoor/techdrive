require "rails_helper"

RSpec.describe "Authentication", type: :system do
  let!(:user) { create(:user, email_address: "ana@example.test") }

  it "signs in with email and password, then signs out" do
    # The home page links to sign-in from the header, the portal band and the footer; use the header's.
    page.driver.browser.manage.window.resize_to(1400, 1400)
    visit root_path
    within("header") { click_on "Sign in" }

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
    expect(page).to have_css("h1", text: /\A(Morning|Afternoon|Evening), Sam\z/)
  end

  it "shows and hides the password, and hides it again on submit" do
    visit login_path
    fill_in "Email address", with: "ana@example.test"
    fill_in "Password", with: "wrong-password"
    toggle = find("button.password-toggle")
    expect(toggle["aria-pressed"]).to eq("false")

    toggle.click
    expect(find_field("Password")["type"]).to eq("text")
    expect(toggle["aria-pressed"]).to eq("true")
    toggle.click
    expect(find_field("Password")["type"]).to eq("password")

    toggle.click
    page.execute_script("document.querySelector('main form').addEventListener('submit', e => { window.typeOnSubmit = e.target.querySelector('#password').type; e.preventDefault() })")
    click_on "Sign in"
    expect(page.evaluate_script("window.typeOnSubmit")).to eq("password")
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
