module Authentication
  extend ActiveSupport::Concern

  SESSION_ENDED_MESSAGE = "Your session has ended. Please sign in again."
  NO_AREA_MESSAGE = "Your account has no area to open yet. Contact Nodeva Digital."

  included do
    before_action :set_current_request_details
    before_action :require_authentication
    before_action :require_mfa_verification
    helper_method :authenticated?
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end
  end

  private
    # Request context for AuditLog.record!.
    def set_current_request_details
      Current.ip_address = request.remote_ip
      Current.user_agent = request.user_agent
      Current.request_id = request.request_id
    end

    def authenticated?
      resume_session
    end

    def require_authentication
      resume_session || request_authentication
    end

    # ADR-010: until an administrator enters the emailed code, the session can
    # reach only the challenge and sign-out.
    def require_mfa_verification
      redirect_to mfa_challenge_path if Current.session&.mfa_pending?
    end

    def resume_session
      Current.session ||= find_session_by_cookie
    end

    # Ends a session whose user is deactivated or that has expired; otherwise
    # records activity and returns it.
    def find_session_by_cookie
      return unless cookies.signed[:session_id]

      session = Session.includes(user: :staff_membership).find_by(id: cookies.signed[:session_id])
      return unless session

      if (reason = ("deactivated" if session.user.deactivated?) || ("expired" if session.expired?))
        session.revoke!(reason: reason)
        cookies.delete(:session_id)
        @session_ended = true
        nil
      else
        session.record_activity
        session
      end
    end

    def request_authentication
      # Only a GET (or HEAD) can be replayed after sign-in; anything else goes to the user's area.
      session[:return_to_after_authenticating] = request.fullpath if request.get? || request.head?
      redirect_to login_path, alert: (SESSION_ENDED_MESSAGE if @session_ended)
    end

    def after_authentication_url
      internal_path(session.delete(:return_to_after_authenticating)) || area_url
    end

    # ADR-024: staff land in /admin and client users in /portal.
    def area_url
      if Current.user.staff?
        admin_root_url
      elsif Current.user.client?
        client_root_url
      else
        flash[:notice] = NO_AREA_MESSAGE
        root_url
      end
    end

    # Accepts only a path on this site, never another host (including the
    # protocol-relative "//host" and "/\host" forms browsers follow).
    def internal_path(path)
      return unless path.is_a?(String) && path.start_with?("/") && !path.start_with?("//", "/\\")

      uri = URI.parse(path)
      path if uri.scheme.nil? && uri.host.nil?
    rescue URI::InvalidURIError
      nil
    end

    def start_new_session_for(user)
      Session.transaction do
        user.update_column(:last_sign_in_at, Time.current)
        user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip, last_active_at: Time.current).tap do |session|
          AuditLog.record!(action: "session.created", actor: user, auditable: user, metadata: { session_id: session.id })
        end
      end.tap do |session|
        Current.session = session
        cookies.signed.permanent[:session_id] = { value: session.id, httponly: true, same_site: :lax }
      end
    end

    def terminate_session
      Current.session.revoke!(reason: "signed_out")
      cookies.delete(:session_id)
    end
end
