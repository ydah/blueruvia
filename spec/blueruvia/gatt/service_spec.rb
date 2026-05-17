# frozen_string_literal: true

RSpec.describe BlueRuvia::GATT::Service do
  let(:device) { BlueRuvia::Device.new(id: '1', name: 'Test', address: 'AA:BB:CC:DD:EE:FF') }
  let(:service) { described_class.new(uuid: '0000180d-0000-1000-8000-00805f9b34fb', device: device) }

  describe '#uuid' do
    it 'returns the service UUID' do
      expect(service.uuid).to eq('0000180d-0000-1000-8000-00805f9b34fb')
    end
  end

  describe '#primary?' do
    it 'defaults to true' do
      expect(service).to be_primary
    end

    context 'when set to false' do
      let(:service) { described_class.new(uuid: 'test', primary: false, device: device) }

      it 'returns false' do
        expect(service).not_to be_primary
      end
    end
  end

  describe '#device' do
    it 'returns the associated device' do
      expect(service.device).to eq(device)
    end
  end

  describe '#get_characteristic' do
    it 'raises NotSupportedError without adapter' do
      expect { service.get_characteristic('heart_rate_measurement') }
        .to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end

  describe '#get_included_services' do
    it 'raises NotSupportedError without adapter' do
      expect { service.get_included_services }.to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end

  context 'with adapter' do
    let(:adapter) { BlueRuvia::Adapters::Mock.new }
    let(:device) do
      BlueRuvia::Device.new(id: '1', name: 'Test', address: 'AA:BB:CC:DD:EE:FF', adapter: adapter)
    end

    before do
      adapter.included_services['0000180d-0000-1000-8000-00805f9b34fb'] = [
        { uuid: '0000180f-0000-1000-8000-00805f9b34fb', primary: true }
      ]
    end

    describe '#get_included_services' do
      it 'returns included services from the adapter' do
        device.gatt.connect

        services = service.get_included_services

        expect(services.size).to eq(1)
        expect(services.first.uuid).to eq('0000180f-0000-1000-8000-00805f9b34fb')
      end

      it 'raises InvalidStateError when the device is disconnected' do
        expect { service.get_included_services }
          .to raise_error(BlueRuvia::Errors::InvalidStateError)
      end

      it 'filters included services through the device service access list' do
        restricted_device = BlueRuvia::Device.new(
          id: '1',
          name: 'Test',
          address: 'AA:BB:CC:DD:EE:FF',
          adapter: adapter,
          allowed_services: ['0000180d-0000-1000-8000-00805f9b34fb']
        )
        restricted_service = described_class.new(uuid: service.uuid, device: restricted_device)
        restricted_device.gatt.connect

        expect(restricted_service.get_included_services).to eq([])
      end

      it 'raises SecurityError when the requested included service is not allowed' do
        restricted_device = BlueRuvia::Device.new(
          id: '1',
          name: 'Test',
          address: 'AA:BB:CC:DD:EE:FF',
          adapter: adapter,
          allowed_services: ['0000180d-0000-1000-8000-00805f9b34fb']
        )
        restricted_service = described_class.new(uuid: service.uuid, device: restricted_device)
        restricted_device.gatt.connect

        expect { restricted_service.get_included_service('battery_service') }
          .to raise_error(BlueRuvia::Errors::SecurityError, /Service not allowed/)
      end
    end

    describe '#get_characteristics' do
      it 'raises InvalidStateError when the device is disconnected' do
        expect { service.get_characteristics }
          .to raise_error(BlueRuvia::Errors::InvalidStateError)
      end

      it 'raises SecurityError when the service was not requested' do
        restricted_device = BlueRuvia::Device.new(
          id: '1',
          name: 'Test',
          address: 'AA:BB:CC:DD:EE:FF',
          adapter: adapter,
          allowed_services: ['0000180f-0000-1000-8000-00805f9b34fb']
        )
        restricted_service = described_class.new(uuid: service.uuid, device: restricted_device)
        restricted_device.gatt.connect

        expect { restricted_service.get_characteristics }
          .to raise_error(BlueRuvia::Errors::SecurityError, /Service not allowed/)
      end
    end
  end
end
