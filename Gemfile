ruby '~> 4.0.0'
source 'https://rubygems.org'

#gem 'compass-rails', git: 'https://github.com/Compass/compass-rails', branch: '2-0-stable'
#gem 'compass-rails', '~> 3.0.2'
gem 'active_attr'
gem 'autoprefixer-rails', '~> 10.6'
gem 'carrierwave'
gem 'select2-rails'
gem 'closure_tree'
gem 'coffee-rails'
gem 'devise'
# gem 'foreman', '~> 0.74.0'
gem 'foreman'

#see unmerged pull request https://github.com/zurb/foundation-sites/pull/8878
#it was breaking the admin document edit form
#gem 'foundation-rails', '~> 5.5.0'
# gem 'foundation-rails', '~> 5.5.0', path: "vendor/gems/foundation-rails-5.5.3.2"
gem 'foundation-rails', git: 'https://github.com/foundation/foundation-rails.git', tag: 'v5.5.3.2'

gem 'loofah', '~> 2.25'
gem 'pdf-reader', '~> 2.16'
gem 'hijri_gem', '~> 0.4.2'
gem 'jquery-rails'
# 8.x ships jQuery UI 1.14, which defines buttonset() and the rest of the
# 1.11 button API only on request. The vendored plupload widget in the
# admin needs that API: see app/assets/javascripts/jquery-ui-back-compat.js.
gem 'jquery-ui-rails', '~> 8.0'
gem 'kramdown', '~> 2.3'
gem 'pg'
# Loaded without its railtie, which would add the middleware in development
# with a 15-second limit. config/initializers/timeout.rb adds it.
gem 'rack-timeout', '~> 0.7', require: 'rack/timeout/base'
gem 'rails', '~> 8.1.0'
gem 'ranked-model'
gem 'rmagick', '~> 7.3'
# gem 'sassc-rails'
gem 'sass-rails'
gem 'sidekiq', '~> 8.1'
gem 'simple_form', '~> 5.3'
gem 'slim-rails'
gem 'sprig', '~> 0.3.1'
gem 'sunspot_rails', '~> 2.2'
# TinyMCE 7 and later are GPL and want a license_key in tinymce.init; 8
# disables the editor without one. Choosing that license is the owner's call.
gem 'tinymce-rails', '~> 6.8'
gem 'turbolinks'
gem 'terser'
gem 'puma', '~> 8.2'
gem 'smart_listing', '~> 1.2'
gem 'font-awesome-sass', '~> 4.3.2.1'
# gem 'font-awesome-sass'
gem 'redis', '~> 6.1'
# Reads the database password at connect time on AWS; see config/initializers/database_password.rb
gem 'aws-sdk-secretsmanager', '~> 1'
gem 'seed_dump'
# gem 'nokogiri', '~> 1.6.8'
gem 'nokogiri'
gem 'rtesseract', '~> 3.1'
gem 'similar_text', '~> 0.0.4'
gem 'jquery-datatables-rails', '~> 3.3.0'
gem 'will_paginate', '~> 4.0'
gem 'awesome_print'
gem 'leaflet-rails'
gem "d3-rails"
gem 'friendly_id', '~> 5.7'
gem 'bootsnap', require: false
gem 'sprockets', '~> 4.4'
# gem 'webpacker'
# Ruby 4.0 drops ostruct from its default gems, so Bundler loads it only
# when it is listed. app/lib/lat_long_importer.rb requires it, and so
# does rtesseract 3.1.4.
gem 'ostruct'
# Ruby 3.4 did the same to csv. The importer requires it, and so does
# sprig.
gem 'csv'

group :development do
  #gem 'quiet_assets'
  gem 'progress_bar'
  gem 'better_errors'
  gem 'binding_of_caller'
  gem 'listen'
end

group :development, :test do
  gem 'factory_bot_rails', '~> 6.5'
  gem 'rb-fsevent'
  gem 'rspec-rails'
  gem 'pry-rails'
  gem 'rails-dom-testing', '~> 2.3'
end

group :test do
  gem 'capybara', '~> 3.40'
  gem 'shoulda-matchers'
end
