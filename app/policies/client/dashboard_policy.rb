# Headless: the portal dashboard is open to every active client user.
class Client::DashboardPolicy < ApplicationPolicy
  def show? = user.client?
end
