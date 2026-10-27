# The signed-in user's own sessions: list them and end any other one.
class Account::SessionsController < ApplicationController
  include AccountArea

  def index
    @sessions = Current.user.sessions.order(last_active_at: :desc).to_a.reject(&:expired?)
  end

  def destroy
    session_to_end = Current.user.sessions.find(params[:id])

    if session_to_end == Current.session
      redirect_to account_sessions_path, alert: "Use Sign out to end this session."
    else
      session_to_end.revoke!(reason: "ended_by_user")
      redirect_to account_sessions_path, notice: "That session is ended.", status: :see_other
    end
  end
end
