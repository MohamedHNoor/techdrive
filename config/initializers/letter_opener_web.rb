# The development email inbox at /letter_opener (letter_opener_web is in the
# Gemfile's development group). It shows each email in a same-origin iframe,
# which the app-wide `frame-ancestors 'none'` would block, so only its own
# pages may be framed by this site. Every other page keeps `'none'`.
if Rails.env.development?
  Rails.application.config.to_prepare do
    LetterOpenerWeb::ApplicationController.content_security_policy do |policy|
      policy.frame_ancestors :self
    end
  end
end
