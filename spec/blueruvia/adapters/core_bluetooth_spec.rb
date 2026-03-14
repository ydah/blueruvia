# frozen_string_literal: true

require 'blueruvia/adapters/core_bluetooth'

RSpec.describe BlueRuvia::Adapters::CoreBluetooth do
  subject(:adapter) { described_class.new }

  describe '#start_scan' do
    it 'raises NotSupportedError' do
      expect { adapter.start_scan }.to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end

  describe '#connect' do
    it 'raises NotSupportedError' do
      expect { adapter.connect('AA:BB:CC:DD:EE:FF') }.to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end

  describe described_class::FFIBindings do
    it 'raises NotSupportedError when loading bindings' do
      expect { described_class.load! }.to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end

  describe BlueRuvia::Adapters::CoreBluetooth::DelegateProxy do
    it 'raises NotSupportedError when instantiated' do
      expect { described_class.new(nil) }.to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end
end
