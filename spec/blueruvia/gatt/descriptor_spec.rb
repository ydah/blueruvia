# frozen_string_literal: true

RSpec.describe BlueRuvia::GATT::Descriptor do
  let(:device) { BlueRuvia::Device.new(id: '1', name: 'Test', address: 'AA:BB:CC:DD:EE:FF') }
  let(:service) do
    BlueRuvia::GATT::Service.new(uuid: '0000180d-0000-1000-8000-00805f9b34fb', device: device)
  end
  let(:characteristic) do
    BlueRuvia::GATT::Characteristic.new(uuid: '00002a37-0000-1000-8000-00805f9b34fb', service: service)
  end
  let(:descriptor) { described_class.new(uuid: '00002902-0000-1000-8000-00805f9b34fb', characteristic: characteristic) }

  describe '#uuid' do
    it 'returns the UUID' do
      expect(descriptor.uuid).to eq('00002902-0000-1000-8000-00805f9b34fb')
    end
  end

  describe '#characteristic' do
    it 'returns the associated characteristic' do
      expect(descriptor.characteristic).to eq(characteristic)
    end
  end

  describe '#value' do
    it 'defaults to nil' do
      expect(descriptor.value).to be_nil
    end
  end

  describe '#read_value' do
    it 'raises NotSupportedError without adapter' do
      expect { descriptor.read_value }.to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end

  describe '#write_value' do
    it 'raises NotSupportedError without adapter' do
      expect { descriptor.write_value('data') }.to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end

  context 'with adapter' do
    let(:adapter) { BlueRuvia::Adapters::Mock.new }
    let(:device) do
      BlueRuvia::Device.new(id: '1', name: 'Test', address: 'AA:BB:CC:DD:EE:FF', adapter: adapter)
    end

    describe '#read_value' do
      it 'raises InvalidStateError when the device is disconnected' do
        expect { descriptor.read_value }
          .to raise_error(BlueRuvia::Errors::InvalidStateError)
      end

      it 'raises SecurityError when the service was not requested' do
        restricted_device = restricted_device_for(adapter)
        restricted_descriptor = restricted_descriptor_for(restricted_device)
        restricted_device.gatt.connect

        expect { restricted_descriptor.read_value }
          .to raise_error(BlueRuvia::Errors::SecurityError, /Service not allowed/)
      end

      it 'reads descriptor values from the adapter' do
        device.gatt.connect
        adapter.set_descriptor_value('00002902-0000-1000-8000-00805f9b34fb', 'value')

        expect(descriptor.read_value).to eq('value')
      end
    end

    describe '#write_value' do
      it 'writes descriptor values via the adapter' do
        device.gatt.connect

        descriptor.write_value('updated')

        expect(descriptor.value).to eq('updated')
      end
    end
  end

  def restricted_device_for(adapter)
    BlueRuvia::Device.new(
      id: '1',
      name: 'Test',
      address: 'AA:BB:CC:DD:EE:FF',
      adapter: adapter,
      allowed_services: ['0000180f-0000-1000-8000-00805f9b34fb']
    )
  end

  def restricted_descriptor_for(restricted_device)
    restricted_service = BlueRuvia::GATT::Service.new(uuid: service.uuid, device: restricted_device)
    restricted_characteristic = BlueRuvia::GATT::Characteristic.new(
      uuid: characteristic.uuid,
      service: restricted_service
    )
    described_class.new(uuid: descriptor.uuid, characteristic: restricted_characteristic)
  end
end
