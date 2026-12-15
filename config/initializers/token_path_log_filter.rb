# Keeps signed invitation, password-reset and proposal review tokens out of the "Started GET ..."
# log line. filter_parameters covers parameters, not path segments.
class TokenPathFilteringLogger < Rails::Rack::Logger
  TOKEN_PATH = %r{("/(?:invitations|reset-password|proposal_reviews)/)[^/"?]+}

  private
    def started_request_message(request)
      super.sub(TOKEN_PATH, '\1[FILTERED]')
    end
end

Rails.application.config.middleware.swap Rails::Rack::Logger, TokenPathFilteringLogger, Rails.application.config.log_tags
