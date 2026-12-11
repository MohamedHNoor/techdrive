# A staff member's own in-app notifications (docs/authorization.md §3.1,
# Notifications): each lists and marks read only those addressed to them, so
# anyone else's is a 404.
class Admin::NotificationPolicy < ApplicationPolicy
  def index? = user.staff?
  def update? = user.staff?

  class Scope < ApplicationPolicy::Scope
    def resolve = user.staff? ? scope.where(recipient: user) : scope.none
  end
end
