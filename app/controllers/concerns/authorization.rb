# Pundit wiring (ADR-011). Policies see the signed-in user from the session,
# never a request parameter.
module Authorization
  extend ActiveSupport::Concern
  # Included as a dependency so the overrides below win over Pundit's defaults.
  include Pundit::Authorization

  included do
    rescue_from Pundit::NotAuthorizedError, with: :forbidden
  end

  private
    def pundit_user = Current.user

    def forbidden
      render file: Rails.public_path.join("403.html"), status: :forbidden, layout: false
    end
end
