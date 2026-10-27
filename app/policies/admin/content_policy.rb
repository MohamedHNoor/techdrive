# CMS content: the administrator and staff with can_manage_content
# (docs/authorization.md §3.1). Used for every CMS record through
# policy_class: / policy_scope_class:, and headless for navigation.
class Admin::ContentPolicy < ApplicationPolicy
  def index? = manage_content?
  def create? = manage_content?
  def update? = manage_content?
  def destroy? = manage_content?

  class Scope < ApplicationPolicy::Scope
    def resolve = user.staff_can?(:manage_content) ? scope.all : scope.none
  end

  private
    def manage_content? = user.staff_can?(:manage_content)
end
