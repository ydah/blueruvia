# frozen_string_literal: true

RSpec.describe BlueRuvia::GATT::Server do
  let(:mock_adapter) { BlueRuvia::Adapters::Mock.new }
  let(:device) { BlueRuvia::Device.new(id: '1', name: 'Test', address: 'AA:BB:CC:DD:EE:FF', adapter: mock_adapter) }
  let(:server) { device.gatt }

  describe '#connect' do
    it 'connects via adapter and sets connected state' do
      server.connect
      expect(device).to be_connected
    end

    it 'leaves the device disconnected when the adapter connect fails' do
      mock_adapter.fail_next!(:connect, BlueRuvia::Errors::ConnectionError.new('connect failed'))

      expect { server.connect }
        .to raise_error(BlueRuvia::Errors::ConnectionError, 'connect failed')
      expect(device).not_to be_connected
      expect(mock_adapter).not_to be_connected('AA:BB:CC:DD:EE:FF')
    end

    it 'disconnects automatically after a block' do
      block_state = []

      result = server.connect do |gatt|
        block_state = [gatt, device.connected?]
        :block_result
      end

      expect([result, block_state, device.connected?]).to eq([:block_result, [server, true], false])
    end

    it 'disconnects automatically when the block raises' do
      expect do
        server.connect { raise 'boom' }
      end.to raise_error(RuntimeError, 'boom')

      expect(device).not_to be_connected
    end
  end

  describe '#disconnect' do
    before { server.connect }

    it 'disconnects via adapter' do
      server.disconnect
      expect(device).not_to be_connected
    end

    it 'emits disconnect events on the device' do
      events = []
      device.on(:gatt_server_disconnected) do |event_device|
        events << [:gatt_server_disconnected, event_device.address]
      end
      device.on(:disconnected) { |event_device| events << [:disconnected, event_device.address] }

      server.disconnect

      expect(events).to eq([
                             [:gatt_server_disconnected, 'AA:BB:CC:DD:EE:FF'],
                             [:disconnected, 'AA:BB:CC:DD:EE:FF']
                           ])
    end

    it 'emits disconnect events when the adapter reports a remote disconnect' do
      events = []
      device.on(:gatt_server_disconnected) do |event_device|
        events << [:gatt_server_disconnected, event_device.address]
      end
      device.on(:disconnected) { |event_device| events << [:disconnected, event_device.address] }

      mock_adapter.simulate_disconnection('AA:BB:CC:DD:EE:FF')

      expect(device).not_to be_connected
      expect(events).to eq([
                             [:gatt_server_disconnected, 'AA:BB:CC:DD:EE:FF'],
                             [:disconnected, 'AA:BB:CC:DD:EE:FF']
                           ])
    end
  end

  describe '#get_primary_services' do
    before do
      server.connect
      mock_adapter.services['AA:BB:CC:DD:EE:FF'] = [
        { uuid: '0000180d-0000-1000-8000-00805f9b34fb', primary: true },
        { uuid: '0000180f-0000-1000-8000-00805f9b34fb', primary: true },
        { uuid: '00001801-0000-1000-8000-00805f9b34fb', primary: false }
      ]
    end

    it 'returns primary services' do
      services = server.get_primary_services
      expect(services.size).to eq(2)
      expect(services).to all(be_a(BlueRuvia::GATT::Service))
    end

    it 'filters by UUID' do
      services = server.get_primary_services('heart_rate')
      expect(services.size).to eq(1)
      expect(services.first.uuid).to eq('0000180d-0000-1000-8000-00805f9b34fb')
    end
  end

  describe '#get_primary_service' do
    before do
      server.connect
      mock_adapter.services['AA:BB:CC:DD:EE:FF'] = [
        { uuid: '0000180d-0000-1000-8000-00805f9b34fb', primary: true }
      ]
    end

    it 'returns a single service' do
      service = server.get_primary_service('heart_rate')
      expect(service).to be_a(BlueRuvia::GATT::Service)
    end

    it 'raises NotFoundError for unknown service' do
      expect { server.get_primary_service('battery_service') }
        .to raise_error(BlueRuvia::Errors::NotFoundError)
    end
  end
end
