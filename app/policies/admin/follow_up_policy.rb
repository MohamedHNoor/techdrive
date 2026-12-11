# Follow-ups on leads (docs/authorization.md §3.1, Leads: follow-ups, feature
# 20). Any active staff member adds follow-ups to the leads they can open and
# marks them done; the lead scope decides which leads, so a lead outside it is
# a 404. Only lead managers choose who a follow-up is for; everyone else's go
# to themselves. "My follow-ups" lists the user's own, on leads they can still
# open.
class Admin::FollowUpPolicy < ApplicationPolicy
  def index? = user.staff?
  def create? = user.staff?
  def complete? = user.staff?
  def choose_assignee? = user.staff_can?(:manage_leads)

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.none unless user.staff?

      scope.where(assigned_to_id: user.id, lead_id: Admin::LeadPolicy::Scope.new(user, Lead).resolve.select(:id))
    end
  end
end
