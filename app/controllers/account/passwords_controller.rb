# Changes the signed-in user's password and ends their other sessions.
class Account::PasswordsController < ApplicationController
  include AccountArea

  rate_limit to: 10, within: 3.minutes, only: :update, with: -> { redirect_to account_path, alert: "Try again later." }

  def update
    @user = Current.user
    passwords = params.expect(user: %i[ current_password password password_confirmation ])

    if @user.change_password(current_password: passwords[:current_password], password: passwords[:password].to_s,
                             password_confirmation: passwords[:password_confirmation].to_s, keep: Current.session)
      redirect_to account_path, notice: "Your password is changed. Other sessions are signed out."
    else
      @password_user = @user
      @user = User.find(@user.id)
      render "accounts/show", status: :unprocessable_content
    end
  end
end
