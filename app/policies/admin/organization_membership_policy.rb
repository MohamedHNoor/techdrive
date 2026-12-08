# A client organisation's contacts (docs/authorization.md §3.1): administrators
# and staff with can_manage_leads invite them, change their role and flags,
# resend a pending invitation, and deactivate or reactivate them. Memberships
# are always loaded through an authorized organisation, so there is no scope.
class Admin::OrganizationMembershipPolicy < ApplicationPolicy
  def create? = user.staff_can?(:manage_leads)
  def update? = create?

  def resend_invitation? = update? && record.active? && record.user.active? && record.user.invitation_pending?
  def deactivate? = update? && record.active?
  def reactivate? = update? && !record.active?
end
