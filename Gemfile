# frozen_string_literal: true

source 'https://rubygems.org'

# Specify your gem's dependencies in blueruvia.gemspec
gemspec

gem 'irb'
gem 'logger'
gem 'rake', '~> 13.0'

gem 'ffi', '~> 1.15'
# The gem package is ruby-dbus, but it is loaded via `require "dbus"`.
gem 'ruby-dbus', '~> 0.16', require: 'dbus' if RUBY_PLATFORM.include?('linux')

group :development, :test do
  gem 'rspec', '~> 3.12'
  gem 'rubocop', '~> 1.50'
  gem 'rubocop-rspec', '~> 3.0'
  gem 'simplecov', '~> 0.22'
  gem 'webmock', '~> 3.23'
  gem 'yard', '~> 0.9'
end
