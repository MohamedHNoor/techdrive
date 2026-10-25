class PasswordsController < ApplicationController
  INVALID_TOKEN_MESSAGE = "Password reset link is invalid or has expired."

  allow_unauthenticated_access
  layout "auth"
  before_action :set_user_by_token, only: %i[ edit update ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to forgot_password_path, alert: "Try again later." }

  def new
  end

  # Same response whether or not an active account has this address.
  def create
    if user = User.active.find_by(email_address: params[:email_address])
      PasswordsMailer.reset(user).deliver_later
    end

    redirect_to login_path, notice: "Password reset instructions sent (if user with that email address exists)."
  end

  def edit
  end

  def update
    passwords = params.expect(user: %i[ password password_confirmation ])

    if @user.reset_password(password: passwords[:password].to_s, password_confirmation: passwords[:password_confirmation].to_s)
      redirect_to login_path, notice: "Your password has been reset. Please sign in."
    else
      render :edit, status: :unprocessable_content
    end
  end

  private
    def set_user_by_token
      @user = User.active.find_by_password_reset_token!(params[:token])
    rescue ActiveSupport::MessageVerifier::InvalidSignature, ActiveRecord::RecordNotFound
      redirect_to forgot_password_path, alert: INVALID_TOKEN_MESSAGE
    end
end
