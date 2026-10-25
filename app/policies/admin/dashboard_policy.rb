# Headless: the internal dashboard is open to every active staff member.
class Admin::DashboardPolicy < ApplicationPolicy
  def show? = user.staff?
end
