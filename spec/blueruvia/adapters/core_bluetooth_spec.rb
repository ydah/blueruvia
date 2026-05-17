# frozen_string_literal: true

require 'blueruvia/adapters/core_bluetooth'

# rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
RSpec.describe BlueRuvia::Adapters::CoreBluetooth do
  subject(:adapter) { described_class.new(client: client, delegate_proxy: delegate_proxy) }

  let(:delegate_proxy) { described_class::DelegateProxy.new }
  let(:client) { instance_double(described_class::ProcessClient) }

  describe '#start_scan' do
    let(:raw_device) do
      {
        'address' => '8f8d8bc5-4d1f-4d53-8700-773ca0bf1ba7',
        'name' => 'Heart Sensor',
        'rssi' => -48,
        'services' => ['180d'],
        'manufacturer_data' => { '76' => ["\x01\x02"].pack('m0') }
      }
    end

    it 'requests a scan and normalizes discovered devices' do
      yielded = []

      allow(client).to receive(:request) do |action, params, timeout:|
        expect(action).to eq('start_scan')
        expect(params).to eq(
          'service_uuids' => ['0000180d-0000-1000-8000-00805f9b34fb'],
          'timeout' => 7
        )
        expect(timeout).to eq(12)
        delegate_proxy.dispatch('name' => 'device_found', 'payload' => raw_device)
        [raw_device]
      end

      devices = adapter.start_scan(filters: [{ services: ['heart_rate'] }], timeout: 7) do |device|
        yielded << device
      end

      expect(devices).to eq(yielded)
      expect(devices.first).to include(
        address: '8f8d8bc5-4d1f-4d53-8700-773ca0bf1ba7',
        name: 'Heart Sensor',
        rssi: -48,
        services: ['0000180d-0000-1000-8000-00805f9b34fb']
      )
      expect(devices.first[:manufacturer_data][76]).to eq("\x01\x02")
    end
  end

  describe '#discover_characteristics' do
    it 'normalizes UUIDs and characteristic properties' do
      allow(client).to receive(:request).and_return(
        [
          {
            'uuid' => '2a37',
            'properties' => {
              'read' => false,
              'notify' => true,
              'write' => false
            }
          }
        ]
      )

      characteristics = adapter.discover_characteristics(
        'device-1',
        'heart_rate'
      )

      expect(characteristics).to eq(
        [
          {
            uuid: '00002a37-0000-1000-8000-00805f9b34fb',
            properties: {
              read: false,
              notify: true,
              write: false
            }
          }
        ]
      )
    end

    it 'preserves every CoreBluetooth property flag emitted by the helper' do
      raw_properties = {
        'broadcast' => true,
        'read' => true,
        'write_without_response' => true,
        'write' => true,
        'notify' => true,
        'indicate' => true,
        'authenticated_signed_writes' => true,
        'extended_properties' => true
      }
      allow(client).to receive(:request).and_return(
        [
          {
            'uuid' => '2a37',
            'properties' => raw_properties
          }
        ]
      )

      characteristics = adapter.discover_characteristics('device-1', 'heart_rate')

      expect(characteristics.first[:properties]).to eq(
        broadcast: true,
        read: true,
        write_without_response: true,
        write: true,
        notify: true,
        indicate: true,
        authenticated_signed_writes: true,
        extended_properties: true
      )
    end
  end

  describe '#read_characteristic' do
    it 'decodes base64 encoded values from the helper' do
      allow(client).to receive(:request).and_return('value' => ['abc'].pack('m0'))

      value = adapter.read_characteristic('device-1', 'heart_rate', 'heart_rate_measurement')

      expect(value).to eq('abc')
    end
  end

  describe '#subscribe_characteristic' do
    before do
      allow(client).to receive(:request).and_return('ok' => true)
    end

    it 'routes notification events to the subscriber block' do
      values = []

      adapter.subscribe_characteristic('device-1', 'heart_rate', 'heart_rate_measurement') do |value|
        values << value
      end

      delegate_proxy.dispatch(
        'name' => 'characteristic_value_changed',
        'payload' => {
          'device_address' => 'device-1',
          'service_uuid' => '0000180d-0000-1000-8000-00805f9b34fb',
          'characteristic_uuid' => '00002a37-0000-1000-8000-00805f9b34fb',
          'value' => ["\x10"].pack('m0')
        }
      )

      expect(values).to eq(["\x10"])

      adapter.unsubscribe_characteristic('device-1', 'heart_rate', 'heart_rate_measurement')

      expect(client).to have_received(:request).with(
        'unsubscribe_characteristic',
        {
          'device_address' => 'device-1',
          'service_uuid' => '0000180d-0000-1000-8000-00805f9b34fb',
          'characteristic_uuid' => '00002a37-0000-1000-8000-00805f9b34fb'
        },
        timeout: 10
      )
    end

    it 'removes local listeners when helper subscription fails' do
      values = []
      allow(client).to receive(:request).and_raise(
        described_class::ProcessClient::CommandError.new('network', 'subscribe failed')
      )

      expect do
        adapter.subscribe_characteristic('device-1', 'heart_rate', 'heart_rate_measurement') do |value|
          values << value
        end
      end.to raise_error(BlueRuvia::Errors::NetworkError, 'subscribe failed')

      dispatch_value_changed(delegate_proxy)

      expect(values).to be_empty
    end

    it 'removes local listeners when helper unsubscription fails' do
      values = []
      allow(client).to receive(:request).and_return('ok' => true)
      adapter.subscribe_characteristic('device-1', 'heart_rate', 'heart_rate_measurement') do |value|
        values << value
      end
      allow(client).to receive(:request).and_raise(
        described_class::ProcessClient::CommandError.new('network', 'unsubscribe failed')
      )

      expect { adapter.unsubscribe_characteristic('device-1', 'heart_rate', 'heart_rate_measurement') }
        .to raise_error(BlueRuvia::Errors::NetworkError, 'unsubscribe failed')

      dispatch_value_changed(delegate_proxy)

      expect(values).to be_empty
    end
  end

  describe '#connect' do
    it 'maps helper command errors to BlueRuvia errors' do
      allow(client).to receive(:request).and_raise(
        described_class::ProcessClient::CommandError.new('connection', 'connect failed')
      )

      expect { adapter.connect('device-1') }
        .to raise_error(BlueRuvia::Errors::ConnectionError, 'connect failed')
    end
  end

  describe 'disconnection callbacks' do
    it 'routes helper disconnect events to the registered callback' do
      events = []

      adapter.register_disconnection_callback('device-1') { events << :disconnected }
      delegate_proxy.dispatch(
        'name' => 'device_disconnected',
        'payload' => { 'device_address' => 'device-1' }
      )
      adapter.unregister_disconnection_callback('device-1')
      delegate_proxy.dispatch(
        'name' => 'device_disconnected',
        'payload' => { 'device_address' => 'device-1' }
      )

      expect(events).to eq([:disconnected])
    end
  end

  describe '#close' do
    it 'closes the underlying helper client' do
      allow(client).to receive(:close)

      adapter.close

      expect(client).to have_received(:close)
    end

    it 'removes registered delegate listeners' do
      events = []
      allow(client).to receive(:request).and_return('ok' => true)
      allow(client).to receive(:close)
      adapter.register_disconnection_callback('device-1') { events << :disconnected }
      adapter.subscribe_characteristic('device-1', 'heart_rate', 'heart_rate_measurement') do
        events << :value_changed
      end

      adapter.close
      dispatch_value_changed(delegate_proxy)
      delegate_proxy.dispatch('name' => 'device_disconnected', 'payload' => { 'device_address' => 'device-1' })

      expect(events).to be_empty
    end
  end

  def dispatch_value_changed(delegate_proxy)
    delegate_proxy.dispatch(
      'name' => 'characteristic_value_changed',
      'payload' => {
        'device_address' => 'device-1',
        'service_uuid' => '0000180d-0000-1000-8000-00805f9b34fb',
        'characteristic_uuid' => '00002a37-0000-1000-8000-00805f9b34fb',
        'value' => ["\x10"].pack('m0')
      }
    )
  end
end
# rubocop:enable RSpec/ExampleLength, RSpec/MultipleExpectations
