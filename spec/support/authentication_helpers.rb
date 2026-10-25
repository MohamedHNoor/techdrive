module AuthenticationHelpers
  def sign_in_as(user, password: "correct-horse-battery")
    post login_path, params: { email_address: user.email_address, password: password }
  end
end

module SystemAuthenticationHelpers
  def sign_in_through_browser(user, password: "correct-horse-battery")
    visit login_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: password
    click_on "Sign in"
    expect(page).to have_button("Sign out")
  end
end

RSpec.configure do |config|
  config.include AuthenticationHelpers, type: :request
  config.include SystemAuthenticationHelpers, type: :system
end
