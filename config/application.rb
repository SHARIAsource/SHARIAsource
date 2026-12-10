require_relative "boot"

require "rails"
# Active Storage, Action Mailbox, Action Text and Action Cable stay out:
# uploads use CarrierWave and nothing uses the other three.
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_view/railtie"
require "sprockets/railtie"
require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Shariasource
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 5.0
    # load_defaults 5.0 keeps the classic autoloader, which Rails 7.0
    # removes. Rails 7.0 has no such setting, so this line goes with the
    # move to it (see #96).
    config.autoloader = :zeitwerk

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # added back after Rails 6.0 upgrade
    config.action_dispatch.default_headers = {
      'X-Frame-Options' => 'ALLOWALL'
    }
    
    #config.assets.paths.concat(
    #  Compass::Frameworks::ALL.map { |f| f.stylesheets_directory }
    #)
    config.active_job.queue_adapter = :sidekiq
    config.autoload_paths << Rails.root.join('lib')
    # end add back
  end
end
