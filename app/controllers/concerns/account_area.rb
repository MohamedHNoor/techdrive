# The account pages belong to every signed-in user, shown inside their own
# area's frame: admin for staff, portal for clients, the auth card otherwise.
module AccountArea
  extend ActiveSupport::Concern

  included do
    layout :account_layout
  end

  private
    def account_layout
      if Current.user.staff? then "admin"
      elsif Current.user.client? then "portal"
      else "auth"
      end
    end
end
