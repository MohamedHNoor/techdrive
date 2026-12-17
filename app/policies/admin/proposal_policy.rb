# Proposals (docs/authorization.md §3.1): administrators and staff with
# can_manage_leads list, view, draft and edit them, from /admin/proposals, a
# lead's page and an organisation's Proposals tab (21b), issue them (22a) and
# revise an issued one into a new draft (22d).
# Controllers authorize the class first, then load proposals through this
# scope, so a proposal outside it is a 404.
class Admin::ProposalPolicy < ApplicationPolicy
  def index? = user.staff_can?(:manage_leads)
  def show? = index?
  def create? = user.staff_can?(:manage_leads)
  def update? = create?
  def issue? = create?
  def revise? = create?

  class Scope < ApplicationPolicy::Scope
    def resolve = user.staff_can?(:manage_leads) ? scope.all : scope.none
  end
end
