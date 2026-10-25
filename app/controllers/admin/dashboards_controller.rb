class Admin::DashboardsController < Admin::BaseController
  def show
    authorize [ :admin, :dashboard ], :show?
  end
end
