# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc,
  # The emailed administrator sign-in code (ADR-010). Exact match, so names
  # that merely contain "code" are still logged.
  /\Acode\z/,
  # An enquiry's sender and message (personal data, PRD §21), and the address
  # an email went to.
  :contact_name, :description, :recipient
]
