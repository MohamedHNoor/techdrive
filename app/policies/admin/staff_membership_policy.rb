# Staff management is for the administrator only (docs/authorization.md §2.1).
# The administrator cannot deactivate themselves, so they can always sign in.
class Admin::StaffMembershipPolicy < ApplicationPolicy
  def index? = user.admin?
  def create? = user.admin?
  def update? = user.admin?

  def deactivate? = update? && !own_membership? && record.user.active?
  def reactivate? = update? && record.user.deactivated?
  def resend_invitation? = update? && record.user.active? && record.user.invitation_pending?

  class Scope < ApplicationPolicy::Scope
    def resolve = user.admin? ? scope.all : scope.none
  end

  private
    def own_membership? = record.user_id == user.id
end
