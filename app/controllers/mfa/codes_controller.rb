# Sends a new sign-in code, replacing the old one (ADR-010): at most one a
# minute and five an hour for each session.
class Mfa::CodesController < ApplicationController
  RESEND_INTERVAL = 1.minute

  skip_before_action :require_mfa_verification
  before_action :require_pending_challenge
  rate_limit to: 5, within: 1.hour, by: -> { Current.session.id }, only: :create,
    with: -> { redirect_to mfa_challenge_path, alert: "Too many codes requested. Try again later." }

  def create
    if Current.session.mfa_code_sent_at&.after?(RESEND_INTERVAL.ago)
      redirect_to mfa_challenge_path, alert: "Wait a minute before asking for another code."
    else
      Mfa::SendCode.call(Current.session)
      redirect_to mfa_challenge_path, notice: "We've sent a new code."
    end
  end

  private
    def require_pending_challenge
      redirect_to after_authentication_url unless Current.session.mfa_pending?
    end
end
