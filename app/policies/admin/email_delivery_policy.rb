# The email log is for administrators only (docs/authorization.md §2.1).
class Admin::EmailDeliveryPolicy < ApplicationPolicy
  def index? = user.admin?

  class Scope < ApplicationPolicy::Scope
    def resolve = user.admin? ? scope.all : scope.none
  end
end
