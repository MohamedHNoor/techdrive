# The signed-in staff member's notifications, newest first, and marking them
# read (docs/authorization.md §3.1, Notifications). Each one links to its
# lead's page, which still applies the lead scope.
class Admin::NotificationsController < Admin::BaseController
  include Pagy::Method

  PER_PAGE = 25
  PAGE_FORMAT = /\A[1-9]\d{0,5}\z/

  # Checked before any lookup, so refused users always get 403, never 404.
  before_action { authorize [ :admin, Notification ], action_name == "index" ? :index? : :update? }

  # A stale link past the last page lands on the last page.
  rescue_from Pagy::RangeError do |error|
    redirect_to admin_notifications_path(page: error.pagy.last)
  end

  def index
    notifications = policy_scope([ :admin, Notification ])
    @any_unread = notifications.unread.exists?
    @pagy, @notifications = pagy(:offset, notifications.newest_first, limit: PER_PAGE, page: requested_page || 1,
                                                                      raise_range_error: true)
  end

  # Back on the same page with no message: the item's link is brought into
  # view and focused, so a keyboard user keeps their place.
  def read
    notification = policy_scope([ :admin, Notification ]).find(params[:id])
    if notification.unread?
      notification.update!(read_at: Time.current)
      Notifications::Notifier.refresh_bell(Current.user)
    end
    redirect_to admin_notifications_path(page: requested_page), flash: { scroll_to: helpers.dom_id(notification) }
  end

  def read_all
    policy_scope([ :admin, Notification ]).unread.update_all(read_at: Time.current, updated_at: Time.current)
    Notifications::Notifier.refresh_bell(Current.user)
    redirect_to admin_notifications_path, notice: "Marked all notifications as read."
  end

  private
    def requested_page
      page = params[:page]
      page.to_i if page.is_a?(String) && page.match?(PAGE_FORMAT)
    end
end
