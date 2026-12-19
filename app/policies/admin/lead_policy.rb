# Leads (docs/authorization.md §3.1, Leads). Administrators and staff with
# can_manage_leads see and work on every lead, and assign leads (assign?, 19b).
# Other active staff see and work on the leads assigned to them: in the enquiry
# list (16a), the lead list (18), the pipeline (19a) and on the lead's page,
# where they change its stage, mark it lost, and archive and restore it
# (update?). Converting a Won lead into a client is for administrators and
# staff with can_manage_leads (convert?, feature 23). Controllers authorize the
# class first, then load leads through this scope, so a lead outside it is a 404.
class Admin::LeadPolicy < ApplicationPolicy
  def index? = user.staff?
  def show? = index?
  def update? = user.staff?
  def assign? = user.staff_can?(:manage_leads)
  def convert? = assign?

  class Scope < ApplicationPolicy::Scope
    def resolve
      if user.staff_can?(:manage_leads) then scope.all
      elsif user.staff? then scope.where(assigned_to_id: user.id)
      else scope.none
      end
    end
  end
end
