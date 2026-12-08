# Invitation acceptance (docs/authorization.md §6): the invitee chooses their
# first password from the emailed link, then signs in.
class InvitationsController < ApplicationController
  INVALID_TOKEN_MESSAGE = "This invitation link is invalid or has expired. Ask a TechDrive administrator for a new one."

  allow_unauthenticated_access
  layout "auth"
  before_action :set_user_by_token

  def show
  end

  def update
    passwords = params.expect(user: %i[ password password_confirmation ])

    if @user.accept_invitation(password: passwords[:password].to_s, password_confirmation: passwords[:password_confirmation].to_s)
      redirect_to login_path, notice: "Your account is ready. Please sign in."
    else
      render :show, status: :unprocessable_content
    end
  end

  private
    # An invitee with no active staff or client membership, for example a
    # contact deactivated before accepting, has nothing to accept.
    def set_user_by_token
      @user = User.active.find_by_token_for!(:invitation, params[:token])
      raise ActiveRecord::RecordNotFound unless @user.staff? || @user.client?
    rescue ActiveSupport::MessageVerifier::InvalidSignature, ActiveRecord::RecordNotFound
      redirect_to login_path, alert: INVALID_TOKEN_MESSAGE
    end
end
