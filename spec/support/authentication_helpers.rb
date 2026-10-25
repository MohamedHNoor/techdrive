module AuthenticationHelpers
  def sign_in_as(user, password: "correct-horse-battery")
    post login_path, params: { email_address: user.email_address, password: password }
  end
end

RSpec.configure do |config|
  config.include AuthenticationHelpers, type: :request
end
