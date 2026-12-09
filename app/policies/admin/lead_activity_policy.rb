# A lead's activity timeline (docs/authorization.md §3.1, Leads: notes):
# administrators and staff with can_manage_leads add notes. Staff will also add
# them to leads assigned to them once assignment exists (feature 19). Activities
# are always loaded through an authorized lead, so there is no scope.
class Admin::LeadActivityPolicy < ApplicationPolicy
  def create? = user.staff_can?(:manage_leads)
end
