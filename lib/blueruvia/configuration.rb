# frozen_string_literal: true

require 'logger'

module BlueRuvia
  class Configuration
    attr_accessor :adapter, :bluez_adapter, :scan_timeout, :connection_timeout, :device_selector, :log_level, :logger

    def initialize
      @adapter = :auto
      @bluez_adapter = :auto
      @scan_timeout = 10
      @connection_timeout = 10
      @device_selector = :first
      @log_level = :info
      @logger = Logger.new($stdout)
    end

    # @return [Symbol] the resolved adapter symbol based on the current platform
    def resolve_adapter
      return @adapter unless @adapter == :auto

      case RUBY_PLATFORM
      when /linux/
        :bluez
      when /darwin/
        :core_bluetooth
      else
        raise Errors::AdapterNotFoundError, "Unsupported platform: #{RUBY_PLATFORM}"
      end
    end
  end
end
