# frozen_string_literal: true

require 'simplecov'
SimpleCov.start do
  add_filter '/spec/'
  minimum_coverage 85
end

require 'blueruvia'
require_relative 'support/mock_adapter'

RSpec.configure do |config|
  config.example_status_persistence_file_path = '.rspec_status'
  config.disable_monkey_patching!

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end

  config.before do
    BlueRuvia.reset_configuration!
    BlueRuvia::Bluetooth.reset!
  end
end
