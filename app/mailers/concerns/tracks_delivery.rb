# Records each email in email_deliveries, from queued to sent (ADR-018,
# docs/integrations.md §3.2). The row exists before its job, and the job gets
# only the row, so job arguments and their log lines hold no personal data.
module TracksDelivery
  extend ActiveSupport::Concern

  included do
    self.delivery_job = EmailDeliveryJob
    around_deliver :track_delivery
  end

  class_methods do
    # Called once the business record is saved. A queue that cannot take the
    # job fails only the email: the record stays, and the log shows the failure.
    def deliver_tracked_later(action, to:, record:)
      delivery = EmailDelivery.create!(mailer: name, action: action.to_s, recipient: to, record:)
      with(delivery:).public_send(action).deliver_later || raise(ActiveJob::EnqueueError, "The delivery job was not enqueued")
      delivery
    rescue ActiveJob::EnqueueError, SolidQueue::Job::EnqueueError => error
      delivery.mark_failed!(error)
      Rails.error.report(error)
      delivery
    end
  end

  private
    def delivery = params.fetch(:delivery)

    # A re-run job finds its row sent or failed and builds nothing, so nothing
    # is delivered. The idempotency key stops Resend sending twice when an
    # attempt that timed out had in fact gone through.
    def tracked_mail(**headers)
      return unless delivery.queued?

      mail(to: delivery.recipient, options: { idempotency_key: "email-delivery/#{delivery.id}" }, **headers)
    end

    # Delivery callbacks run even when the action built no message.
    def track_delivery
      return yield unless message.is_a?(Mail::Message)

      delivery.update!(attempts: delivery.attempts + 1)
      begin
        yield
      rescue => error
        delivery.record_error!(error)
        raise
      end
      delivery.update!(status: "sent", sent_at: Time.current, subject: message.subject, provider_message_id: provider_message_id,
                       error_class: nil, error_message: nil)
    end

    # Other delivery methods give every message a Message-ID of their own.
    def provider_message_id = (message.message_id if message.delivery_method.is_a?(Resend::Mailer))
end
