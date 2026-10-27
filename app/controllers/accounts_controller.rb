# The signed-in user's own profile; every lookup goes through Current.user.
class AccountsController < ApplicationController
  include AccountArea

  def show
    @user = Current.user
  end

  def update
    @user = Current.user

    if @user.update(params.expect(user: %i[ name time_zone ]))
      redirect_to account_path, notice: "Your profile is saved."
    else
      render :show, status: :unprocessable_content
    end
  end
end
