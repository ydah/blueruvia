# frozen_string_literal: true

RSpec.describe BlueRuvia::Bluetooth do
  let(:mock_adapter) { BlueRuvia::Adapters::Mock.new }

  before do
    described_class.send(:adapter=, mock_adapter)
  end

  describe '.request_device' do
    context 'with accept_all_devices' do
      before do
        mock_adapter.devices = [
          { address: 'AA:BB:CC:DD:EE:FF', name: 'TestDevice', services: [] }
        ]
      end

      it 'returns a Device' do
        device = described_class.request_device(accept_all_devices: true)
        expect(device).to be_a(BlueRuvia::Device)
        expect(device.name).to eq('TestDevice')
        expect(device.address).to eq('AA:BB:CC:DD:EE:FF')
      end
    end

    context 'with service filter' do
      before do
        mock_adapter.devices = [
          {
            address: 'AA:BB:CC:DD:EE:FF',
            name: 'HeartRate',
            services: ['0000180d-0000-1000-8000-00805f9b34fb']
          }
        ]
      end

      it 'returns matching device' do
        device = described_class.request_device(filters: [{ services: ['heart_rate'] }])
        expect(device.name).to eq('HeartRate')
      end
    end

    context 'when no device found' do
      before { mock_adapter.devices = [] }

      it 'raises TimeoutError' do
        expect { described_class.request_device(accept_all_devices: true) }
          .to raise_error(BlueRuvia::Errors::TimeoutError)
      end
    end

    context 'with invalid options' do
      it 'raises error for missing filters and accept_all_devices' do
        expect { described_class.request_device }
          .to raise_error(BlueRuvia::Errors::BlueRuviaError)
      end
    end
  end

  describe '.devices' do
    it 'returns an empty array initially' do
      expect(described_class.devices).to eq([])
    end

    it 'tracks discovered devices' do
      mock_adapter.devices = [{ address: 'AA:BB:CC:DD:EE:FF', name: 'Test', services: [] }]
      described_class.request_device(accept_all_devices: true)

      expect(described_class.devices.size).to eq(1)
    end
  end

  describe '.scanning?' do
    it 'returns false when not scanning' do
      expect(described_class).not_to be_scanning
    end
  end
end
