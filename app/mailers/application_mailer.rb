class ApplicationMailer < ActionMailer::Base
  default from: -> { ENV.fetch("MAIL_FROM", "TechDrive <hello@example.test>") }
  layout "mailer"
end
