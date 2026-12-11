require "active_support/core_ext/integer/time"

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.cache_classes = true

  # Eager load code on boot. This eager loads most of Rails and
  # your application in memory, allowing both threaded web servers
  # and those relying on copy on write to perform better.
  # Rake tasks automatically ignore this option for performance.
  config.eager_load = true

  # Full error reports are disabled and caching is turned on.
  config.consider_all_requests_local       = false
  config.action_controller.perform_caching = true

  # Ensures that a master key has been made available in either ENV["RAILS_MASTER_KEY"]
  # or in config/master.key. This key is used to decrypt credentials (and other encrypted files).
  # config.require_master_key = true

  # Disable serving static files from the `/public` folder by default since
  # Apache or NGINX already handles this.
  config.public_file_server.enabled = ENV['RAILS_SERVE_STATIC_FILES'].present?
  # CloudFront keeps anything that arrives without Cache-Control for a day.
  # Uploads are replaced and taken down under the same path, so keep the edge
  # and browser TTL short. Assets are fingerprinted and revalidate cheaply.
  config.public_file_server.headers = { 'cache-control' => 'public, max-age=300' }

  # Compress with a preprocessor.
  # config.assets.js_compressor = :uglifier #try to comment this out to see if ES6 will work - https://github.com/browserify-rails/browserify-rails/issues/137
  # config.assets.js_compressor = Uglifier.new(harmony: true)
  config.assets.js_compressor = :terser
  # config.assets.css_compressor = :sass
  config.tinymce.install = :copy

  # Do not fallback to assets pipeline if a precompiled asset is missed.
  config.assets.compile = false
  
  config.assets.digest=true
  
  # Temp - debug Rails asset pipeline - breaks
  # config.assets.debug = true
  config.assets.debug = false

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.asset_host = 'http://assets.example.com'

  # Specifies the header that your server uses for sending files.
  # config.action_dispatch.x_sendfile_header = 'X-Sendfile' # for Apache
  # config.action_dispatch.x_sendfile_header = 'X-Accel-Redirect' # for NGINX

  # Mount Action Cable outside main process or domain.
  # config.action_cable.mount_path = nil
  # config.action_cable.url = 'wss://example.com/cable'
  # config.action_cable.allowed_request_origins = [ 'http://example.com', /http:\/\/example.*/ ]

  # Force all access to the app over SSL, use Strict-Transport-Security, and use secure cookies.
  # config.force_ssl = true

  # Include generic and useful information about system operation, but avoid logging too much
  # information to avoid inadvertent exposure of personally identifiable information (PII).
  config.log_level = :info

  # Prepend all log lines with the following tags.
  config.log_tags = [ :request_id ] # Rails 5.2 and 6.0 app:update
  # config.log_tags = [ :subdomain, :uuid ] Rails 5.1

  # Shared with the Sidekiq worker, which writes counts and expires fragments.
  # The namespace changed with the move to Rails 8.1, which writes entries
  # that Rails 6.1 cannot read. With a namespace of its own, tasks on the
  # old image never meet them during a deploy or after a rollback.
  config.cache_store = :redis_cache_store, { url: ENV['REDIS_URL'], password: ENV['REDIS_PASSWORD'], namespace: 'cache-rails81' }

  # Use a real queuing backend for Active Job (and separate queues per environment).
  # config.active_job.queue_adapter     = :resque
  # config.active_job.queue_name_prefix = "shariasource_production"

  config.action_mailer.perform_caching = false

  # Ignore bad email addresses and do not raise email delivery errors.
  # Set this to true and configure the email server for immediate delivery to raise delivery errors.
  # config.action_mailer.raise_delivery_errors = false

  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  config.i18n.fallbacks = true

  # Send deprecation notices to registered listeners.
  config.active_support.deprecation = :notify

  # Log disallowed deprecations.
  config.active_support.disallowed_deprecation = :log

  # Tell Active Support which deprecation messages to disallow.
  config.active_support.disallowed_deprecation_warnings = []

  # Use default logging formatter so that PID and timestamp are not suppressed.
  config.log_formatter = ::Logger::Formatter.new

  # Use a different logger for distributed setups.
  # require "syslog/logger"
  # config.logger = ActiveSupport::TaggedLogging.new(Syslog::Logger.new 'app-name')

  if ENV["RAILS_LOG_TO_STDOUT"].present?
    logger           = ActiveSupport::Logger.new(STDOUT)
    logger.formatter = config.log_formatter
    config.logger    = ActiveSupport::TaggedLogging.new(logger)
  end

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false
  
  # Email config
  #config.action_mailer.delivery_method = :smtp
  #config.action_mailer.default_url_options = {
  #  host: ENV['SS_ACTION_MAILER_DEFAULT_URL_HOST']
  #}
  #config.default_url_options = {
  #  host: ENV['SS_ACTION_MAILER_DEFAULT_URL_HOST']
  #}
  #config.action_mailer.smtp_settings = {
  #  address: ENV['SS_SMTP_ADDRESS'],
  #  port: ENV['SS_SMTP_PORT'],
  #  domain: ENV['SS_SMTP_DOMAIN'] || ENV['LOCAL_DOMAIN'],
  #  openssl_verify_mode: ENV['SS_SMTP_OPENSSL_VERIFY_MODE'],
  #  enable_starttls_auto: ENV['SS_SMTP_ENABLE_STARTTLS_AUTO'] || true,
  #}
  #config.action_mailer.default_options = {
  #  from: ENV['SS_ACTION_MAILER_DEFAULT_FROM']
  #}

  # Inserts middleware to perform automatic connection switching.
  # The `database_selector` hash is used to pass options to the DatabaseSelector
  # middleware. The `delay` is used to determine how long to wait after a write
  # to send a subsequent read to the primary.
  #
  # The `database_resolver` class is used by the middleware to determine which
  # database is appropriate to use based on the time delay.
  #
  # The `database_resolver_context` class is used by the middleware to set
  # timestamps for the last write to the primary. The resolver uses the context
  # class timestamps to determine how long to wait before reading from the
  # replica.
  #
  # By default Rails will store a last write timestamp in the session. The
  # DatabaseSelector middleware is designed as such you can define your own
  # strategy for connection switching and pass that into the middleware through
  # these configuration options.
  # config.active_record.database_selector = { delay: 2.seconds }
  # config.active_record.database_resolver = ActiveRecord::Middleware::DatabaseSelector::Resolver
  # config.active_record.database_resolver_context = ActiveRecord::Middleware::DatabaseSelector::Resolver::Session

  config.action_mailer.smtp_settings = {
    address: ENV['SMTP_HOST'],
    port: Integer(ENV.fetch('SMTP_PORT', 587)),
    user_name: ENV['SMTP_USERNAME'],
    password: ENV['SMTP_PASSWORD'],
    domain: 'shariasource.com',
    authentication: :plain,
    enable_starttls_auto: true
  }
  config.action_mailer.delivery_method = :smtp
  # No SMTP host means no mail: staging runs without one so it cannot email
  # real users from a copy of the data.
  config.action_mailer.perform_deliveries = ENV['SMTP_HOST'].present?
  config.action_mailer.default_url_options = { host: ENV.fetch('APP_HOST', 'shariasource.com'), protocol: 'https' }
  config.action_mailer.default_options = {
    from: ENV.fetch('MAIL_FROM', 'no-reply@shariasource.com')
  }
end
