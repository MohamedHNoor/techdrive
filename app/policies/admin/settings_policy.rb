# Headless: agency settings are administrator-only (docs/authorization.md §2.1).
class Admin::SettingsPolicy < ApplicationPolicy
  def show? = user.admin?
  def update? = user.admin?
end
