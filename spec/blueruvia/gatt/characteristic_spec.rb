# frozen_string_literal: true

RSpec.describe BlueRuvia::GATT::Characteristic do
  let(:device) { BlueRuvia::Device.new(id: '1', name: 'Test', address: 'AA:BB:CC:DD:EE:FF') }
  let(:service) do
    BlueRuvia::GATT::Service.new(uuid: '0000180d-0000-1000-8000-00805f9b34fb', device: device)
  end
  let(:characteristic) do
    described_class.new(
      uuid: '00002a37-0000-1000-8000-00805f9b34fb',
      service: service,
      properties: BlueRuvia::GATT::CharacteristicProperties.new(read: true, notify: true)
    )
  end

  describe '#uuid' do
    it 'returns the UUID' do
      expect(characteristic.uuid).to eq('00002a37-0000-1000-8000-00805f9b34fb')
    end
  end

  describe '#service' do
    it 'returns the associated service' do
      expect(characteristic.service).to eq(service)
    end
  end

  describe '#properties' do
    it 'returns the properties object' do
      expect(characteristic.properties).to be_a(BlueRuvia::GATT::CharacteristicProperties)
      expect(characteristic.properties.read?).to be true
      expect(characteristic.properties.notify?).to be true
    end
  end

  describe '#value' do
    it 'defaults to nil' do
      expect(characteristic.value).to be_nil
    end
  end

  describe '#notifying?' do
    it 'defaults to false' do
      expect(characteristic).not_to be_notifying
    end
  end

  describe '#read_value' do
    it 'raises NotSupportedError without adapter' do
      expect { characteristic.read_value }.to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end

  describe '#write_value' do
    it 'raises NotSupportedError without adapter' do
      expect { characteristic.write_value('data') }.to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end

  describe '#start_notifications' do
    it 'raises NotSupportedError without adapter' do
      expect { characteristic.start_notifications }.to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end

  describe '#get_descriptors' do
    it 'raises NotSupportedError without adapter' do
      expect { characteristic.get_descriptors }.to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end

  it 'includes Events::Emitter' do
    expect(characteristic).to respond_to(:on, :off, :emit)
  end

  context 'with adapter' do
    let(:adapter) { BlueRuvia::Adapters::Mock.new }
    let(:device) do
      BlueRuvia::Device.new(id: '1', name: 'Test', address: 'AA:BB:CC:DD:EE:FF', adapter: adapter)
    end

    before do
      adapter.descriptors['00002a37-0000-1000-8000-00805f9b34fb'] = [
        { uuid: '00002902-0000-1000-8000-00805f9b34fb' }
      ]
    end

    describe '#get_descriptors' do
      it 'returns descriptors from the adapter' do
        descriptors = characteristic.get_descriptors

        expect(descriptors.size).to eq(1)
        expect(descriptors.first).to be_a(BlueRuvia::GATT::Descriptor)
      end
    end
  end
end
