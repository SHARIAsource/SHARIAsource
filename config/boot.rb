ENV['BUNDLE_GEMFILE'] ||= File.expand_path('../Gemfile', __dir__)
ENV['EXECJS_RUNTIME'] ||= 'Node'

require "bundler/setup" # Set up gems listed in the Gemfile.
# Rails 6.1 expects Logger to be loaded already. concurrent-ruby stopped
# loading it in 1.3.5.
require "logger"
require "bootsnap/setup" # Speed up boot time by caching expensive operations.
