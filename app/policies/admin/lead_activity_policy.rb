# A lead's activity timeline (docs/authorization.md §3.1, Leads: notes): any
# active staff member adds notes to the leads they can open. Activities are
# always loaded through a lead from Admin::LeadPolicy::Scope, so a lead outside
# it is a 404 and this policy needs no scope.
class Admin::LeadActivityPolicy < ApplicationPolicy
  def create? = user.staff?
end
