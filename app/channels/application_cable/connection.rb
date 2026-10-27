module ApplicationCable
  # Identifies the user from the signed session cookie, with the same rules as
  # a page request: no expired session, no deactivated user, and no administrator
  # still waiting to enter their sign-in code (ADR-010).
  class Connection < ActionCable::Connection::Base
    identified_by :current_user

    def connect
      self.current_user = find_verified_user
    end

    private
      def find_verified_user
        session = Session.includes(user: :staff_membership).find_by(id: cookies.signed[:session_id]) if cookies.signed[:session_id]

        if session && !session.expired? && session.user.active? && !session.mfa_pending?
          session.user
        else
          reject_unauthorized_connection
        end
      end
  end
end
