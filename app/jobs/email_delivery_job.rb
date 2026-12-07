# Delivers TracksDelivery mail (docs/integrations.md §3.2). Network trouble and
# Resend's rate limit and server errors are retried, five attempts in all;
# anything else fails at once. Either way the row ends failed and the error is
# reported.
class EmailDeliveryJob < ActionMailer::MailDeliveryJob
  RETRYABLE_ERRORS = [ Net::OpenTimeout, Net::ReadTimeout, Net::WriteTimeout, EOFError, Errno::ECONNREFUSED, Errno::ECONNRESET,
                       Errno::ETIMEDOUT, Errno::EHOSTUNREACH, Errno::ENETUNREACH, Errno::EPIPE, SocketError,
                       OpenSSL::SSL::SSLError, Resend::Error::ServerError ].freeze

  # The handler declared last wins, so each line narrows the ones above it.
  rescue_from(StandardError) { |error| fail_delivery(error) }
  retry_on(*RETRYABLE_ERRORS, wait: :polynomially_longer, attempts: 5) { |job, error| job.fail_delivery(error) }
  # resend files these 4xx answers under ServerError, but no retry can fix them.
  rescue_from(Resend::Error::InvalidRequestError, Resend::Error::NotFoundError) { |error| fail_delivery(error) }
  discard_on ActiveJob::DeserializationError

  def fail_delivery(error)
    arguments.last.dig(:params, :delivery)&.mark_failed!(error)
    Rails.error.report(error)
  end
end
