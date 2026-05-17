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

  describe '#on_value_changed' do
    it 'registers value_changed listeners' do
      values = []
      characteristic.on_value_changed { |value| values << value }

      characteristic.emit(:value_changed, 'value')

      expect(values).to eq(['value'])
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

    describe '#read_value' do
      it 'raises InvalidStateError when the device is disconnected' do
        expect { characteristic.read_value }
          .to raise_error(BlueRuvia::Errors::InvalidStateError)
      end

      it 'raises SecurityError when the service was not requested' do
        restricted_device = restricted_device_for(adapter)
        restricted_characteristic = restricted_characteristic_for(restricted_device)
        restricted_device.gatt.connect

        expect { restricted_characteristic.read_value }
          .to raise_error(BlueRuvia::Errors::SecurityError, /Service not allowed/)
      end

      it 'raises NotSupportedError when the characteristic is not readable' do
        device.gatt.connect
        unreadable = described_class.new(
          uuid: '00002a38-0000-1000-8000-00805f9b34fb',
          service: service,
          properties: BlueRuvia::GATT::CharacteristicProperties.new
        )

        expect { unreadable.read_value }
          .to raise_error(BlueRuvia::Errors::NotSupportedError, /does not support read/)
      end

      it 'reads and stores values when supported' do
        device.gatt.connect
        adapter.set_characteristic_value('00002a37-0000-1000-8000-00805f9b34fb', 'value')

        expect(characteristic.read_value).to eq('value')
        expect(characteristic.value).to eq('value')
      end

      it 'can exercise adapter read failures through the mock adapter' do
        device.gatt.connect
        adapter.fail_next!(:read_characteristic, BlueRuvia::Errors::NetworkError.new('read failed'))

        expect { characteristic.read_value }
          .to raise_error(BlueRuvia::Errors::NetworkError, 'read failed')
      end
    end

    describe '#write_value' do
      it 'raises NotSupportedError when write with response is unsupported' do
        device.gatt.connect

        expect { characteristic.write_value('value') }
          .to raise_error(BlueRuvia::Errors::NotSupportedError, /does not support write/)
      end

      it 'writes and stores values when supported' do
        device.gatt.connect
        writable = described_class.new(
          uuid: '00002a38-0000-1000-8000-00805f9b34fb',
          service: service,
          properties: BlueRuvia::GATT::CharacteristicProperties.new(write: true)
        )

        writable.write_value('updated')

        expect(writable.value).to eq('updated')
      end
    end

    describe '#write_value_with_response' do
      it 'aliases write_value' do
        expect(characteristic.method(:write_value_with_response)).to eq(characteristic.method(:write_value))
      end
    end

    describe '#write_value_without_response' do
      it 'raises NotSupportedError when write without response is unsupported' do
        device.gatt.connect

        expect { characteristic.write_value_without_response('value') }
          .to raise_error(BlueRuvia::Errors::NotSupportedError, /does not support write without response/)
      end

      it 'writes and stores values when supported' do
        device.gatt.connect
        writable = described_class.new(
          uuid: '00002a39-0000-1000-8000-00805f9b34fb',
          service: service,
          properties: BlueRuvia::GATT::CharacteristicProperties.new(write_without_response: true)
        )

        writable.write_value_without_response('updated')

        expect(writable.value).to eq('updated')
      end
    end

    describe '#start_notifications' do
      it 'raises NotSupportedError when notifications are unsupported' do
        device.gatt.connect
        silent = described_class.new(
          uuid: '00002a38-0000-1000-8000-00805f9b34fb',
          service: service,
          properties: BlueRuvia::GATT::CharacteristicProperties.new(read: true)
        )

        expect { silent.start_notifications }
          .to raise_error(BlueRuvia::Errors::NotSupportedError, /does not support notifications/)
      end

      it 'does not subscribe twice when already notifying' do
        allow(adapter).to receive(:subscribe_characteristic).and_call_original
        device.gatt.connect

        2.times { characteristic.start_notifications }

        expect(adapter).to have_received(:subscribe_characteristic).once
      end

      it 'clears notifying state when the device disconnects' do
        device.gatt.connect
        characteristic.start_notifications

        adapter.simulate_disconnection('AA:BB:CC:DD:EE:FF')

        expect(characteristic).not_to be_notifying
      end
    end

    describe '#stop_notifications' do
      it 'does not unsubscribe when notifications are already stopped' do
        allow(adapter).to receive(:unsubscribe_characteristic).and_call_original
        device.gatt.connect

        characteristic.stop_notifications

        expect(adapter).not_to have_received(:unsubscribe_characteristic)
      end
    end

    describe '#get_descriptors' do
      it 'returns descriptors from the adapter' do
        device.gatt.connect

        descriptors = characteristic.get_descriptors

        expect(descriptors.size).to eq(1)
        expect(descriptors.first).to be_a(BlueRuvia::GATT::Descriptor)
      end

      it 'raises InvalidStateError when the device is disconnected' do
        expect { characteristic.get_descriptors }
          .to raise_error(BlueRuvia::Errors::InvalidStateError)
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

  def restricted_characteristic_for(restricted_device)
    restricted_service = BlueRuvia::GATT::Service.new(uuid: service.uuid, device: restricted_device)
    described_class.new(
      uuid: characteristic.uuid,
      service: restricted_service,
      properties: characteristic.properties
    )
  end
end
