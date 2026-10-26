# The emailed sign-in code an administrator enters after their password (ADR-010).
class Mfa::ChallengesController < ApplicationController
  MESSAGES = {
    expired: "That code has expired. Send a new code.",
    locked: "Too many incorrect codes. Send a new code."
  }.freeze

  layout "auth"
  skip_before_action :require_mfa_verification
  before_action :require_pending_challenge

  def show
  end

  def update
    case result = Mfa::VerifyCode.call(Current.session, params[:code])
    when :verified
      redirect_to after_authentication_url
    else
      @error = result == :wrong ? wrong_code_message : MESSAGES.fetch(result)
      render :show, status: :unprocessable_content
    end
  end

  private
    def require_pending_challenge
      redirect_to after_authentication_url unless Current.session.mfa_pending?
    end

    def wrong_code_message
      left = Session::MFA_MAX_ATTEMPTS - Current.session.mfa_code_attempts
      "That code is incorrect. #{helpers.pluralize(left, "attempt")} left."
    end
end
