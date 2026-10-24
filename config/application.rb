require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_mailbox/engine"
require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
# require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module NodevaDigitalApp
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # NodevaFormBuilder renders field errors itself, so Rails must not wrap
    # invalid fields in div.field_with_errors.
    config.action_view.field_error_proc = ->(html_tag, _instance) { html_tag }

    # New Zealand defaults (A-11). Times are still stored in UTC.
    config.time_zone = "Pacific/Auckland"
    config.i18n.available_locales = [ :en, :"en-NZ" ]
    config.i18n.default_locale = :"en-NZ"
    # en-NZ only overrides date and time formats; everything else comes from en.
    config.i18n.fallbacks = [ :en ]
    # config.eager_load_paths << Rails.root.join("extras")

    # Don't generate system test files.
    config.generators.system_tests = nil
  end
end
