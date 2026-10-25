# Client portal (docs/authorization.md §1). Load records only through policy
# scopes or an authorized parent; misses and refusals are both 404 so the portal
# never reveals what exists.
class Client::BaseController < ApplicationController
  layout "portal"

  before_action :require_client
  after_action :verify_authorized
  # A condition, not `only:`, so controllers without an index action still load.
  after_action :verify_policy_scoped, if: -> { action_name == "index" }

  private
    def require_client
      raise Pundit::NotAuthorizedError, "clients only" unless Current.user.client?
    end

    def forbidden
      render file: Rails.public_path.join("404.html"), status: :not_found, layout: false
    end
end
