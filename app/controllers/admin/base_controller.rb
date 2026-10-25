# Internal dashboard for administrators and staff (ADR-005). Load records only
# through policy scopes or an authorized parent, never Model.find(params[:id])
# (docs/authorization.md §1).
class Admin::BaseController < ApplicationController
  layout "admin"

  before_action :require_staff
  after_action :verify_authorized
  # A condition, not `only:`, so controllers without an index action still load.
  after_action :verify_policy_scoped, if: -> { action_name == "index" }

  private
    def require_staff
      raise Pundit::NotAuthorizedError, "staff only" unless Current.user.staff?
    end
end
