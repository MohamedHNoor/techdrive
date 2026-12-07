# Client organisations (docs/authorization.md §3.1): administrators and staff
# with can_manage_leads list, view, create and edit them; archive and restore
# are edits. Feature 24 opens list and show to staff for the organisations of
# their projects, through this scope.
class Admin::ClientOrganizationPolicy < ApplicationPolicy
  def index? = user.staff_can?(:manage_leads)
  def show? = index?
  def create? = user.staff_can?(:manage_leads)
  def update? = create?

  class Scope < ApplicationPolicy::Scope
    def resolve = user.staff_can?(:manage_leads) ? scope.all : scope.none
  end
end
