class SessionsController < ApplicationController
  FAILURE_MESSAGE = "Try another email address or password."

  allow_unauthenticated_access only: %i[ new create ]
  skip_before_action :require_mfa_verification, only: :destroy
  layout "auth"
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to login_path, alert: "Try again later." }

  def new
    redirect_to area_url if authenticated?
  end

  # Unknown, deactivated and wrong-password attempts get the same response.
  def create
    email_address, password = string_param(:email_address), string_param(:password)

    if user = User.active.authenticate_by(email_address: email_address, password: password)
      new_session = start_new_session_for(user)

      # ADR-010: an administrator's session waits for the emailed code.
      if new_session.mfa_required?
        Mfa::SendCode.call(new_session)
        redirect_to mfa_challenge_path
      else
        redirect_to after_authentication_url
      end
    else
      AuditLog.record!(action: "session.failed", actor_label: "user", auditable: User.find_by(email_address: email_address),
        metadata: { reason: "invalid_credentials" })
      @email_address = email_address
      @failed = true
      render :new, status: :unprocessable_content
    end
  end

  def destroy
    terminate_session
    redirect_to login_path, notice: "You have signed out.", status: :see_other
  end

  private
    # Missing or non-scalar values become "" so they take the generic failure path.
    def string_param(key)
      value = params[key]
      value.is_a?(String) ? value : ""
    end
end
