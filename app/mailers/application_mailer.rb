class ApplicationMailer < ActionMailer::Base
  default from: -> { ENV.fetch("MAIL_FROM", "TechDrive <hello@example.test>") }
  layout "mailer"

  # The agency inbox for staff notices: new enquiries and proposal decisions.
  # Production refuses to boot without it (config/environments/production.rb).
  def self.admin_notification_email = ENV["ADMIN_NOTIFICATION_EMAIL"].presence || "admin@example.test"

  # Action Mailer logs each delivered message in full at debug level, and mail
  # carries sign-in codes and enquiry details (F-18). Rails 8.1 logs the whole
  # delivery event only at debug, so silencing it below info drops that dump.
  around_deliver :deliver_without_logging_message

  private
    def deliver_without_logging_message(&)
      logger ? logger.silence(Logger::INFO, &) : yield
    end
end
