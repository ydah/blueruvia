# frozen_string_literal: true

source 'https://rubygems.org'

# Specify your gem's dependencies in blueruvia.gemspec
gemspec

gem 'irb'
gem 'logger'
gem 'rake', '~> 13.0'

gem 'dbus', '~> 0.16' if RUBY_PLATFORM.include?('linux')

gem 'ffi', '~> 1.15' if RUBY_PLATFORM.include?('darwin')

group :development, :test do
  gem 'rspec', '~> 3.12'
  gem 'rubocop', '~> 1.50'
  gem 'rubocop-rspec', '~> 3.0'
  gem 'simplecov', '~> 0.22'
  gem 'yard', '~> 0.9'
end
