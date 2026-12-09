# Leads (docs/authorization.md §3.1, Leads: list/show): administrators and
# staff with can_manage_leads see every lead, in the enquiry list (16a) and the
# lead list (18). Staff will also see the leads assigned to them once
# assignment exists (feature 19), through this scope.
class Admin::LeadPolicy < ApplicationPolicy
  def index? = user.staff_can?(:manage_leads)
  def show? = index?

  class Scope < ApplicationPolicy::Scope
    def resolve = user.staff_can?(:manage_leads) ? scope.all : scope.none
  end
end
