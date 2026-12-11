ruby '2.7.8'
source 'https://rubygems.org'

#gem 'compass-rails', git: 'https://github.com/Compass/compass-rails', branch: '2-0-stable'
#gem 'compass-rails', '~> 3.0.2'
gem 'active_attr'
gem 'autoprefixer-rails', '~> 7.1.0'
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

gem 'loofah', '~>2.19.1'
gem 'pdf-reader', '~> 1.4.0'
gem 'hijri_gem', '~> 0.4.2'
gem 'jquery-rails'
# 8.x ships jQuery UI 1.14, which defines buttonset() and the rest of the
# 1.11 button API only on request. The vendored plupload widget in the
# admin needs that API: see app/assets/javascripts/jquery-ui-back-compat.js.
gem 'jquery-ui-rails', '~> 8.0'
gem 'kramdown', '~> 2.3'
gem 'pg'
gem 'rack-timeout', '~> 0.0.4'
gem 'rails', '~> 6.1'
# ActiveSupport 6.1 passes quirks_mode to JSON.generate, which json 3 rejects.
gem 'json', '~> 2.21'
gem 'ranked-model'
gem 'rmagick', '~> 5.5'
# gem 'sassc-rails'
gem 'sass-rails'
gem 'sidekiq', '~> 7.3'
gem 'simple_form', '~> 5.3'
gem 'slim-rails'
gem 'sprig', '~> 0.1.6'
gem 'sunspot_rails', '~> 2.2'
# rsolr needs faraday. Its 2.x security fixes need Ruby 3, so stay on the
# patched 1.10 line.
gem 'faraday', '~> 1.10', '>= 1.10.6'
# TinyMCE 7 and later are GPL and want a license_key in tinymce.init; 8
# disables the editor without one. Choosing that license is the owner's call.
gem 'tinymce-rails', '~> 6.8'
gem 'turbolinks'
gem 'terser'
gem 'unicorn', '~> 4.8.0'
gem 'smart_listing', '~> 1.2'
gem 'font-awesome-sass', '~> 4.3.2.1'
# gem 'font-awesome-sass'
gem 'redis', '~> 5.0', '>= 5.0.7'
# Reads the database password at connect time on AWS; see config/initializers/database_password.rb
gem 'aws-sdk-secretsmanager', '~> 1'
gem 'seed_dump'
# gem 'nokogiri', '~> 1.6.8'
gem 'nokogiri'
gem 'rtesseract', '~> 2.0', '>= 2.0.1'
gem 'similar_text', '~> 0.0.4'
gem 'jquery-datatables-rails', '~> 3.3.0'
gem 'will_paginate', '~> 3.1'
gem 'awesome_print'
gem 'leaflet-rails'
gem "d3-rails"
gem 'friendly_id', '~> 5.2.0'
gem 'bootsnap', require: false
gem 'sprockets', '~> 3.7.2'
# gem 'webpacker'
# Ruby 4.0 drops ostruct from its default gems, so Bundler loads it only
# when it is listed. app/lib/lat_long_importer.rb requires it, and so
# does rtesseract 3.1.4.
gem 'ostruct'
# Ruby 3.4 did the same to csv. The importer requires it, and so does
# sprig.
gem 'csv'

group :development do
  gem 'annotate'
  #gem 'quiet_assets'
  gem 'sunspot_solr', '~> 2.1.1'
  gem 'progress_bar'
  gem 'better_errors'
  gem 'binding_of_caller'
  gem 'listen'
end

group :development, :test do
  gem 'factory_bot_rails', '< 5.0.0'
  gem 'rb-fsevent'
  gem 'rspec-rails'
  gem 'pry-rails'
  gem 'rails-dom-testing', '~> 2.0.3'
end

group :test do
  gem 'capybara', '~> 2.3.0'
  gem 'shoulda-matchers'
end
