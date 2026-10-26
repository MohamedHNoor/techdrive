module MfaCodeHelpers
  MFA_SUBJECT = "Your Nodeva Digital sign-in code".freeze

  # The code from the newest sign-in code email (delivered at once, ADR-010).
  def last_mfa_code
    mail = ActionMailer::Base.deliveries.reverse.find { it.subject == MFA_SUBJECT }
    mail&.text_part&.body.to_s[/\b\d{6}\b/]
  end
end

module AuthenticationHelpers
  include MfaCodeHelpers

  # Administrators also enter the emailed code unless mfa: false.
  def sign_in_as(user, password: "correct-horse-battery", mfa: true)
    post login_path, params: { email_address: user.email_address, password: password }
    patch mfa_challenge_path, params: { code: last_mfa_code } if mfa && response.location == mfa_challenge_url
  end
end

module SystemAuthenticationHelpers
  include MfaCodeHelpers

  def sign_in_through_browser(user, password: "correct-horse-battery")
    visit login_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: password
    click_on "Sign in"

    if user.admin?
      expect(page).to have_field("Verification code")
      fill_in "Verification code", with: last_mfa_code
      click_on "Verify"
      expect(page).to have_no_field("Verification code")
    end
    expect(page).to have_button("Sign out")
  end
end

RSpec.configure do |config|
  config.include AuthenticationHelpers, type: :request
  config.include SystemAuthenticationHelpers, type: :system
end
