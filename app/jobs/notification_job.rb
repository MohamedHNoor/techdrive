# Delivers one notification event through Notifications::Notifier. It has no
# automatic retries, so a retry can never notify someone twice, and it is
# dropped when the lead or a user it names no longer exists.
class NotificationJob < ApplicationJob
  discard_on ActiveJob::DeserializationError

  def perform(event, lead, actor: nil, recipient: nil)
    Notifications::Notifier.deliver(event, lead, actor: actor, recipient: recipient)
  end
end
