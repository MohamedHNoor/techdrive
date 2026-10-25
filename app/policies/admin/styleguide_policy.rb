# Headless: the component styleguide is for administrators only.
class Admin::StyleguidePolicy < ApplicationPolicy
  def show? = user.admin?
  def update? = user.admin?
end
