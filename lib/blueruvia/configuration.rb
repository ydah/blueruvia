# frozen_string_literal: true

require 'logger'

module BlueRuvia
  class Configuration
    LOG_LEVELS = {
      debug: Logger::DEBUG,
      info: Logger::INFO,
      warn: Logger::WARN,
      error: Logger::ERROR,
      fatal: Logger::FATAL,
      unknown: Logger::UNKNOWN
    }.freeze

    attr_accessor :adapter, :bluez_adapter, :scan_timeout, :connection_timeout, :device_selector
    attr_reader :log_level, :logger

    def initialize
      @adapter = :auto
      @bluez_adapter = :auto
      @scan_timeout = 10
      @connection_timeout = 10
      @device_selector = :first
      @logger = Logger.new($stdout)
      self.log_level = :info
    end

    def log_level=(level)
      @log_level = normalize_log_level(level)
      apply_logger_level
    end

    def logger=(logger)
      @logger = logger
      apply_logger_level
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

    private

    def normalize_log_level(level)
      return level if level.is_a?(Integer)

      level.to_s.downcase.to_sym
    end

    def apply_logger_level
      return unless @logger.respond_to?(:level=)

      @logger.level = logger_level_value
    end

    def logger_level_value
      return @log_level if @log_level.is_a?(Integer)

      LOG_LEVELS.fetch(@log_level) { raise ArgumentError, "Unknown log level: #{@log_level.inspect}" }
    end
  end
end
