class ApplicationMailer < ActionMailer::Base
  default from: -> { ENV.fetch("MAIL_FROM", "TechDrive <hello@example.test>") }
  layout "mailer"

  # Action Mailer logs each delivered message in full at debug level, and mail
  # carries sign-in codes and enquiry details (F-18). Rails 8.1 logs the whole
  # delivery event only at debug, so silencing it below info drops that dump.
  around_deliver :deliver_without_logging_message

  private
    def deliver_without_logging_message(&)
      logger ? logger.silence(Logger::INFO, &) : yield
    end
end
