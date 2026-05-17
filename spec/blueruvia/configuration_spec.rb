# frozen_string_literal: true

require 'stringio'

RSpec.describe BlueRuvia::Configuration do
  subject(:config) { described_class.new }

  describe 'default values' do
    it 'sets adapter to :auto' do
      expect(config.adapter).to eq(:auto)
    end

    it 'sets bluez_adapter to :auto' do
      expect(config.bluez_adapter).to eq(:auto)
    end

    it 'sets scan_timeout to 10' do
      expect(config.scan_timeout).to eq(10)
    end

    it 'sets connection_timeout to 10' do
      expect(config.connection_timeout).to eq(10)
    end

    it 'sets device_selector to :first' do
      expect(config.device_selector).to eq(:first)
    end

    it 'sets log_level to :info' do
      expect(config.log_level).to eq(:info)
    end

    it 'sets logger to a Logger instance' do
      expect(config.logger).to be_a(Logger)
    end

    it 'applies the default log level to the logger' do
      expect(config.logger.level).to eq(Logger::INFO)
    end
  end

  describe '#resolve_adapter' do
    context 'when adapter is explicitly set' do
      before { config.adapter = :bluez }

      it 'returns the explicit adapter' do
        expect(config.resolve_adapter).to eq(:bluez)
      end
    end

    context 'when adapter is :auto' do
      it 'resolves based on RUBY_PLATFORM' do
        result = config.resolve_adapter
        case RUBY_PLATFORM
        when /linux/
          expect(result).to eq(:bluez)
        when /darwin/
          expect(result).to eq(:core_bluetooth)
        end
      end
    end
  end

  describe 'BlueRuvia.configure' do
    it 'allows block-based configuration' do
      BlueRuvia.configure do |c|
        c.scan_timeout = 20
        c.adapter = :bluez
      end

      expect(BlueRuvia.configuration.scan_timeout).to eq(20)
      expect(BlueRuvia.configuration.adapter).to eq(:bluez)
    end

    it 'keeps logger level in sync with log_level' do
      logger = Logger.new(StringIO.new)

      BlueRuvia.configure do |c|
        c.logger = logger
        c.log_level = :debug
      end

      expect(logger.level).to eq(Logger::DEBUG)
    end
  end

  describe 'BlueRuvia.reset_configuration!' do
    it 'resets to default values' do
      BlueRuvia.configure { |c| c.scan_timeout = 99 }
      BlueRuvia.reset_configuration!

      expect(BlueRuvia.configuration.scan_timeout).to eq(10)
    end
  end
end
