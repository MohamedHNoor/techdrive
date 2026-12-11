# In-app notifications for staff (ADR-023). Callers enqueue an event here, and
# NotificationJob has the notifier deliver it: the recipients are worked out
# when the job runs, so someone who lost access since is skipped. Each
# notification copies the names it shows, as plain text, so listing them needs
# no lookups. Each recipient's bell then updates live.
class Notifications::Notifier
  # A website enquiry became a lead: every lead manager hears of it.
  def self.enquiry_received(lead) = enqueue("enquiry.received", lead)

  # Someone assigned a lead to `to`. Unassigning, and assigning yourself, notify no one.
  def self.lead_assigned(lead, to:, by:)
    enqueue("lead.assigned", lead, actor: by, recipient: to) unless to.nil? || to == by
  end

  # Called by NotificationJob. Creates one row per recipient in one transaction.
  def self.deliver(event, lead, actor: nil, recipient: nil)
    recipients, params = case event
    when "enquiry.received"
      [ User.lead_managers.to_a, { "contact_name" => lead.contact_name, "service_label" => lead.service_label } ]
    when "lead.assigned"
      [ [ recipient ].select { still_assigned?(lead, it, actor) }, { "contact_name" => lead.contact_name, "actor_name" => actor.name } ]
    else
      raise ArgumentError, "unknown notification event #{event.inspect}"
    end

    notifications = Notification.transaction do
      recipients.map { Notification.create!(recipient: it, actor: actor, event: event, notifiable: lead, params: params) }
    end
    recipients.each { refresh_bell(it) }
    notifications
  end

  # Replaces the bell in every admin tab the user has open with their unread
  # count. It renders outside any request, so the bell gets the count alone.
  def self.refresh_bell(user)
    Turbo::StreamsChannel.broadcast_replace_to(user, :notifications, target: "notification_bell", partial: "components/notification_bell",
                                                                     locals: { count: user.notifications.unread.count })
  end

  # A queue that is down or refuses the job loses the notification, which is
  # reported; the request that caused it, such as a visitor's enquiry, carries on.
  def self.enqueue(...)
    NotificationJob.perform_later(...) || raise(ActiveJob::EnqueueError, "The notification job was not enqueued")
  rescue ActiveJob::EnqueueError, SolidQueue::Job::EnqueueError => error
    Rails.error.report(error)
    nil
  end

  # The assignee may have changed, or lost access, between the assignment and the job.
  def self.still_assigned?(lead, user, actor)
    user != actor && lead.assigned_to_id == user.id && User.assignable.exists?(id: user.id)
  end
  private_class_method :enqueue, :still_assigned?
end
