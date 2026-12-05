class Admin::DashboardsController < Admin::BaseController
  def show
    authorize [ :admin, :dashboard ], :show?
    @stats = [
      [ "Team members", StaffMembership.where(deactivated_at: nil).joins(:user).merge(User.active).count ],
      [ "Client organisations", ClientOrganization.active.count ],
      [ "Client users", OrganizationMembership.active.joins(:user).merge(User.active).distinct.count(:user_id) ],
      [ "Invitations pending", User.active.where(invitation_accepted_at: nil).count ]
    ]
  end
end
