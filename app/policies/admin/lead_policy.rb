# Leads (docs/authorization.md §3.1, Leads): administrators and staff with
# can_manage_leads see every lead, in the enquiry list (16a), the lead list (18)
# and the pipeline (19a). They also change a lead's stage, mark it lost, and
# archive and restore it (update?, 19a). Staff will also see and work on the
# leads assigned to them once assignment exists (feature 19b), through this
# scope.
class Admin::LeadPolicy < ApplicationPolicy
  def index? = user.staff_can?(:manage_leads)
  def show? = index?
  def update? = user.staff_can?(:manage_leads)

  class Scope < ApplicationPolicy::Scope
    def resolve = user.staff_can?(:manage_leads) ? scope.all : scope.none
  end
end
