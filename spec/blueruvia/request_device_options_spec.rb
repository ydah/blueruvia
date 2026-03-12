# frozen_string_literal: true

RSpec.describe BlueRuvia::RequestDeviceOptions do
  describe 'validation' do
    it 'raises error when both filters and accept_all_devices are specified' do
      expect { described_class.new(filters: [{ services: ['heart_rate'] }], accept_all_devices: true) }
        .to raise_error(BlueRuvia::Errors::BlueRuviaError, /Cannot specify both/)
    end

    it 'raises error when neither filters nor accept_all_devices is specified' do
      expect { described_class.new }
        .to raise_error(BlueRuvia::Errors::BlueRuviaError, /Must specify either/)
    end

    it 'raises error when filters array is empty' do
      expect { described_class.new(filters: []) }
        .to raise_error(BlueRuvia::Errors::BlueRuviaError, /must not be empty/)
    end

    it 'accepts valid filters' do
      expect { described_class.new(filters: [{ services: ['heart_rate'] }]) }.not_to raise_error
    end

    it 'accepts accept_all_devices' do
      expect { described_class.new(accept_all_devices: true) }.not_to raise_error
    end
  end

  describe '#matches?' do
    context 'with accept_all_devices' do
      let(:options) { described_class.new(accept_all_devices: true) }

      it 'matches any device' do
        expect(options.matches?(name: 'Any', services: [])).to be true
      end
    end

    context 'with service filter' do
      let(:options) { described_class.new(filters: [{ services: ['heart_rate'] }]) }

      it 'matches device with the service' do
        device_info = { name: 'HR', services: ['0000180d-0000-1000-8000-00805f9b34fb'] }
        expect(options.matches?(device_info)).to be true
      end

      it 'does not match device without the service' do
        expect(options.matches?(name: 'Other', services: [])).to be false
      end
    end

    context 'with name filter' do
      let(:options) { described_class.new(filters: [{ name: 'MyDevice' }]) }

      it 'matches device with exact name' do
        expect(options.matches?(name: 'MyDevice', services: [])).to be true
      end

      it 'does not match different name' do
        expect(options.matches?(name: 'Other', services: [])).to be false
      end
    end

    context 'with name_prefix filter' do
      let(:options) { described_class.new(filters: [{ name_prefix: 'Arduino' }]) }

      it 'matches device with matching prefix' do
        expect(options.matches?(name: 'Arduino_001', services: [])).to be true
      end

      it 'does not match device without matching prefix' do
        expect(options.matches?(name: 'ESP32', services: [])).to be false
      end
    end
  end
end
