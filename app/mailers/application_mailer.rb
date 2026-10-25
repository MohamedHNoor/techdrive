class ApplicationMailer < ActionMailer::Base
  default from: -> { ENV.fetch("MAIL_FROM", "Nodeva Digital <hello@example.test>") }
  layout "mailer"
end
