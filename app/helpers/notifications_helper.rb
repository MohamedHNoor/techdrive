module NotificationsHelper
  # What a notification shows: an icon, its text, an optional second line and
  # where it leads. The params were copied when it was created, and every value
  # is plain text for the view to escape. Raises KeyError for an event without
  # a display, so a later feature can't forget one.
  def notification_display(notification)
    params = notification.params
    display = case notification.event
    when "enquiry.received"
      { icon: "inbox", text: "New enquiry from #{params["contact_name"]}", detail: params["service_label"].presence }
    when "lead.assigned"
      { icon: "users", text: "#{params["actor_name"]} assigned you #{params["contact_name"]}", detail: nil }
    else
      raise KeyError, "no display for notification event #{notification.event.inspect}"
    end

    display.merge(path: admin_lead_path(notification.notifiable_id))
  end
end
