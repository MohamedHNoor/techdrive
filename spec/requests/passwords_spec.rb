require "rails_helper"

RSpec.describe "Passwords", type: :request do
  include ActiveJob::TestHelper

  let(:user) { create(:user, email_address: "ana@example.test") }
  let(:generic_notice) { "Password reset instructions sent (if user with that email address exists)." }

  it "shows the reset request form at /forgot-password" do
    get "/forgot-password"

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Forgot your password?", %(action="/forgot-password"))
  end

  describe "POST /forgot-password" do
    it "emails an active user" do
      user

      expect { post forgot_password_path, params: { email_address: "Ana@Example.test" } }
        .to have_enqueued_mail(PasswordsMailer, :reset).with(user)

      expect(response).to redirect_to(login_path)
      expect(flash[:notice]).to eq(generic_notice)
    end

    it "gives the same response and sends nothing for an unknown address" do
      expect { post forgot_password_path, params: { email_address: "nobody@example.test" } }.not_to have_enqueued_mail

      expect(response).to redirect_to(login_path)
      expect(flash[:notice]).to eq(generic_notice)
    end

    it "gives the same response and sends nothing for a deactivated user" do
      user.update_column(:deactivated_at, Time.current)

      expect { post forgot_password_path, params: { email_address: user.email_address } }.not_to have_enqueued_mail

      expect(response).to redirect_to(login_path)
      expect(flash[:notice]).to eq(generic_notice)
    end
  end

  describe "GET /reset-password/:token/edit" do
    it "shows the new-password form for a valid token" do
      get "/reset-password/#{user.password_reset_token}/edit"

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Choose a new password")
    end

    it "refuses a tampered token" do
      get edit_password_path("not-a-token")

      expect(response).to redirect_to(forgot_password_path)
      expect(flash[:alert]).to eq(PasswordsController::INVALID_TOKEN_MESSAGE)
    end

    it "refuses an expired token" do
      token = user.password_reset_token
      travel user.password_reset_token_expires_in + 1.second

      get edit_password_path(token)

      expect(response).to redirect_to(forgot_password_path)
    end

    it "refuses a token for a deactivated user" do
      token = user.password_reset_token
      user.update_column(:deactivated_at, Time.current)

      get edit_password_path(token)

      expect(response).to redirect_to(forgot_password_path)
      expect(flash[:alert]).to eq(PasswordsController::INVALID_TOKEN_MESSAGE)
    end
  end

  describe "PUT /reset-password/:token" do
    def reset(password, confirmation = password, token: user.password_reset_token)
      put password_path(token), params: { user: { password: password, password_confirmation: confirmation } }
    end

    it "sets the new password, ends every session and records the reset" do
      create_list(:session, 2, user: user)

      reset("new-password-123")

      expect(response).to redirect_to(login_path)
      expect(user.reload.authenticate("new-password-123")).to be_truthy
      expect(user.sessions).to be_empty
      expect(AuditLog.last).to have_attributes(action: "password.reset", actor: user, auditable: user, metadata: {})
    end

    it "makes the token single use" do
      token = user.password_reset_token
      reset("new-password-123", token: token)

      reset("another-password", token: token)

      expect(response).to redirect_to(forgot_password_path)
    end

    it "re-renders with linked errors when the passwords do not match" do
      reset("new-password-123", "different-123")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Password confirmation doesn&#39;t match Password")
      expect(response.body).to include(%(href="#user_password_confirmation"))
      expect(user.reload.authenticate("correct-horse-battery")).to be_truthy
    end

    it "rejects a password shorter than #{User::MINIMUM_PASSWORD_LENGTH} characters" do
      reset("short12")

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Password is too short")
    end

    it "rejects a blank password" do
      reset("")

      expect(response).to have_http_status(:unprocessable_content)
      expect(AuditLog.where(action: "password.reset")).to be_empty
    end
  end
end

RSpec.describe "Passwords with malformed input", type: :request do
  it "returns 400 when the user parameters are missing" do
    user = create(:user)

    put password_path(user.password_reset_token), params: { password: "new-password-123" }

    expect(response).to have_http_status(:bad_request)
    expect(user.reload.authenticate("correct-horse-battery")).to be_truthy
  end
end
