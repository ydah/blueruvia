# frozen_string_literal: true

# rubocop:disable RSpec/MultipleMemoizedHelpers, RSpec/MultipleExpectations, RSpec/ExampleLength, RSpec/VerifiedDoubles

require 'blueruvia/adapters/bluez'

unless defined?(DBus::Error)
  module DBus
    class Error < StandardError; end
  end
end

RSpec.describe BlueRuvia::Adapters::BlueZ do
  let(:dbus_connection) { instance_double(BlueRuvia::Adapters::BlueZ::DBusConnection) }
  let(:object_manager) { instance_double(BlueRuvia::Adapters::BlueZ::ObjectManager) }
  let(:signal_handler) { instance_double(BlueRuvia::Adapters::BlueZ::SignalHandler) }
  let(:adapter_proxy) { double('AdapterProxy', SetDiscoveryFilter: nil, StartDiscovery: nil, StopDiscovery: nil) }
  let(:device_proxy) { double('DeviceProxy', Connect: nil, Disconnect: nil) }
  let(:characteristic_proxy) do
    double('CharacteristicProxy', ReadValue: [[1, 2, 3]], WriteValue: nil, StartNotify: nil, StopNotify: nil)
  end
  let(:descriptor_proxy) { double('DescriptorProxy', ReadValue: [[4, 5]], WriteValue: nil) }
  let(:service_objects) do
    {
      '/org/bluez/hci0/dev_AA_BB/service0001' => {
        described_class::SERVICE_INTERFACE => {
          'UUID' => '0000180d-0000-1000-8000-00805f9b34fb',
          'Primary' => true,
          'Includes' => ['/org/bluez/hci0/dev_AA_BB/service0002']
        }
      },
      '/org/bluez/hci0/dev_AA_BB/service0002' => {
        described_class::SERVICE_INTERFACE => {
          'UUID' => '0000180f-0000-1000-8000-00805f9b34fb',
          'Primary' => true,
          'Includes' => []
        }
      }
    }
  end
  let(:characteristic_objects) do
    {
      '/org/bluez/hci0/dev_AA_BB/service0001/char0001' => {
        described_class::CHARACTERISTIC_INTERFACE => {
          'UUID' => '00002a37-0000-1000-8000-00805f9b34fb',
          'Flags' => %w[read notify]
        }
      },
      '/org/bluez/hci0/dev_AA_BB/service0002/char0002' => {
        described_class::CHARACTERISTIC_INTERFACE => {
          'UUID' => '00002a19-0000-1000-8000-00805f9b34fb',
          'Flags' => ['read']
        }
      }
    }
  end
  let(:descriptor_objects) do
    {
      '/org/bluez/hci0/dev_AA_BB/service0001/char0001/desc0001' => {
        described_class::DESCRIPTOR_INTERFACE => {
          'UUID' => '00002902-0000-1000-8000-00805f9b34fb'
        }
      }
    }
  end
  let(:adapter) do
    described_class.new(
      dbus_connection: dbus_connection,
      object_manager: object_manager,
      signal_handler: signal_handler,
      poll_interval: 0
    )
  end

  before do
    allow(object_manager)
      .to receive(:find_objects_by_interface)
      .with(described_class::ADAPTER_INTERFACE)
      .and_return(
        '/org/bluez/hci0' => {
          described_class::ADAPTER_INTERFACE => { 'Powered' => true }
        }
      )
    allow(object_manager)
      .to receive(:find_objects_by_interface)
      .with(described_class::DEVICE_INTERFACE)
      .and_return({})
    allow(object_manager)
      .to receive(:find_device_objects)
      .with(described_class::ADAPTER_PATH, 'AA:BB')
      .and_return(
        '/org/bluez/hci0/dev_AA_BB' => {
          described_class::DEVICE_INTERFACE => {
            'Connected' => false,
            'ServicesResolved' => true
          }
        }
      )
    allow(dbus_connection).to receive(:adapter_proxy).with(described_class::ADAPTER_PATH).and_return(adapter_proxy)
    allow(dbus_connection).to receive(:proxy)
    allow(dbus_connection).to receive(:process)
    allow(signal_handler).to receive(:unsubscribe)
    allow(object_manager)
      .to receive(:find_objects_by_interface)
      .with(described_class::SERVICE_INTERFACE)
      .and_return(service_objects)
    allow(object_manager)
      .to receive(:find_objects_by_interface)
      .with(described_class::CHARACTERISTIC_INTERFACE)
      .and_return(characteristic_objects)
    allow(object_manager)
      .to receive(:find_objects_by_interface)
      .with(described_class::DESCRIPTOR_INTERFACE)
      .and_return(descriptor_objects)
  end

  describe '#start_scan' do
    it 'starts discovery, collects signals, and stops scanning' do
      allow(signal_handler).to receive(:subscribe) do |_path, _interface, signal_name, **_options, &block|
        if signal_name == 'InterfacesAdded'
          block.call([
                       '/org/bluez/hci0/dev_AA_BB',
                       {
                         described_class::DEVICE_INTERFACE => {
                           'Address' => 'AA:BB',
                           'Name' => 'Heart',
                           'RSSI' => -40,
                           'UUIDs' => ['0000180d-0000-1000-8000-00805f9b34fb'],
                           'ManufacturerData' => { 76 => [1, 2, 3] }
                         }
                       }
                     ])
        end
        "#{signal_name}-subscription"
      end
      allow(adapter).to receive(:process_scan_events) { adapter.stop_scan }

      devices = adapter.start_scan(filters: [{ services: ['heart_rate'] }], timeout: 1)

      expect(adapter_proxy).to have_received(:SetDiscoveryFilter).with(
        { 'Transport' => 'le', 'UUIDs' => ['0000180d-0000-1000-8000-00805f9b34fb'] }
      )
      expect(adapter_proxy).to have_received(:StartDiscovery)
      expect(adapter_proxy).to have_received(:StopDiscovery)
      expect(signal_handler).to have_received(:unsubscribe).with('InterfacesAdded-subscription')
      expect(signal_handler).to have_received(:unsubscribe).with('PropertiesChanged-subscription')
      expect(devices).to eq([
                              {
                                address: 'AA:BB',
                                name: 'Heart',
                                rssi: -40,
                                services: ['0000180d-0000-1000-8000-00805f9b34fb'],
                                manufacturer_data: { 76 => [1, 2, 3].pack('C*') }
                              }
                            ])
    end

    it 'merges BlueZ PropertiesChanged advertisement updates during scan' do
      discovery_callback = nil
      properties_callback = nil
      allow(signal_handler).to receive(:subscribe) do |_path, _interface, signal_name, **_options, &block|
        case signal_name
        when 'InterfacesAdded'
          discovery_callback = block
          'discovery-subscription'
        when 'PropertiesChanged'
          properties_callback = block
          'properties-subscription'
        end
      end
      allow(adapter).to receive(:process_scan_events) do
        discovery_callback.call([
                                  '/org/bluez/hci0/dev_AA_BB',
                                  {
                                    described_class::DEVICE_INTERFACE => {
                                      'Address' => 'AA:BB',
                                      'Name' => 'Heart',
                                      'RSSI' => -60,
                                      'UUIDs' => ['0000180d-0000-1000-8000-00805f9b34fb'],
                                      'ManufacturerData' => { 76 => [1, 2, 3] }
                                    }
                                  }
                                ])
        properties_callback.call(
          [
            described_class::DEVICE_INTERFACE,
            {
              'RSSI' => -42,
              'UUIDs' => %w[
                0000180d-0000-1000-8000-00805f9b34fb
                0000180f-0000-1000-8000-00805f9b34fb
              ],
              'ManufacturerData' => { 76 => [9] }
            },
            []
          ],
          '/org/bluez/hci0/dev_AA_BB'
        )
        adapter.stop_scan
      end

      devices = adapter.start_scan(filters: [], timeout: 1)

      expect(devices).to eq([
                              {
                                address: 'AA:BB',
                                name: 'Heart',
                                rssi: -42,
                                services: %w[
                                  0000180d-0000-1000-8000-00805f9b34fb
                                  0000180f-0000-1000-8000-00805f9b34fb
                                ],
                                manufacturer_data: { 76 => [9].pack('C*') }
                              }
                            ])
    end

    it 'includes cached BlueZ devices in scan results' do
      allow(signal_handler).to receive(:subscribe).and_return('scan-subscription')
      allow(object_manager)
        .to receive(:find_objects_by_interface)
        .with(described_class::DEVICE_INTERFACE)
        .and_return(
          '/org/bluez/hci0/dev_CC_DD' => {
            described_class::DEVICE_INTERFACE => {
              'Address' => 'CC:DD',
              'Name' => 'Cached',
              'RSSI' => -60,
              'UUIDs' => ['0000180f-0000-1000-8000-00805f9b34fb']
            }
          }
        )
      allow(adapter).to receive(:process_scan_events) { adapter.stop_scan }

      devices = adapter.start_scan(filters: [], timeout: 1)

      expect(devices).to include(
        address: 'CC:DD',
        name: 'Cached',
        rssi: -60,
        services: ['0000180f-0000-1000-8000-00805f9b34fb'],
        manufacturer_data: {}
      )
    end

    it 'uses the configured BlueZ adapter path' do
      hci1_adapter = described_class.new(
        dbus_connection: dbus_connection,
        object_manager: object_manager,
        signal_handler: signal_handler,
        bluez_adapter: 'hci1',
        poll_interval: 0
      )
      allow(dbus_connection).to receive(:adapter_proxy).with('/org/bluez/hci1').and_return(adapter_proxy)
      allow(signal_handler).to receive(:subscribe).and_return('scan-subscription')
      allow(adapter_proxy).to receive(:StopDiscovery)
      allow(hci1_adapter).to receive(:process_scan_events) { hci1_adapter.stop_scan }

      hci1_adapter.start_scan(filters: [], timeout: 1)

      expect(dbus_connection).to have_received(:adapter_proxy).with('/org/bluez/hci1').at_least(:once)
    end

    it 'auto-selects a powered BlueZ adapter' do
      hci1_adapter = described_class.new(
        dbus_connection: dbus_connection,
        object_manager: object_manager,
        signal_handler: signal_handler,
        poll_interval: 0
      )
      allow(object_manager)
        .to receive(:find_objects_by_interface)
        .with(described_class::ADAPTER_INTERFACE)
        .and_return(
          '/org/bluez/hci0' => {
            described_class::ADAPTER_INTERFACE => { 'Powered' => false }
          },
          '/org/bluez/hci1' => {
            described_class::ADAPTER_INTERFACE => { 'Powered' => true }
          }
        )
      allow(dbus_connection).to receive(:adapter_proxy).with('/org/bluez/hci1').and_return(adapter_proxy)
      allow(signal_handler).to receive(:subscribe).and_return('scan-subscription')
      allow(adapter_proxy).to receive(:StopDiscovery)
      allow(hci1_adapter).to receive(:process_scan_events) { hci1_adapter.stop_scan }

      hci1_adapter.start_scan(filters: [], timeout: 1)

      expect(dbus_connection).to have_received(:adapter_proxy).with('/org/bluez/hci1').at_least(:once)
    end
  end

  describe '#connect' do
    it 'connects to the device and subscribes to property changes' do
      allow(signal_handler).to receive(:subscribe).and_return('device-subscription')
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB', described_class::DEVICE_INTERFACE)
        .and_return(device_proxy)

      adapter.connect('AA:BB')

      expect(device_proxy).to have_received(:Connect)
      expect(signal_handler).to have_received(:subscribe).with(
        '/org/bluez/hci0/dev_AA_BB',
        described_class::PROPERTIES_INTERFACE,
        'PropertiesChanged'
      )
    end

    it 'raises ConnectionError when services are not resolved before timeout' do
      BlueRuvia.configure { |config| config.connection_timeout = 0 }
      allow(signal_handler).to receive(:subscribe).and_return('device-subscription')
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB', described_class::DEVICE_INTERFACE)
        .and_return(device_proxy)
      allow(object_manager)
        .to receive(:find_device_objects)
        .with(described_class::ADAPTER_PATH, 'AA:BB')
        .and_return(
          '/org/bluez/hci0/dev_AA_BB' => {
            described_class::DEVICE_INTERFACE => { 'ServicesResolved' => false }
          }
        )

      expect { adapter.connect('AA:BB') }
        .to raise_error(BlueRuvia::Errors::ConnectionError, /ServicesResolved/)
    end

    it 'maps permission errors to SecurityError' do
      allow(signal_handler).to receive(:subscribe).and_return('device-subscription')
      allow(device_proxy).to receive(:Connect).and_raise(DBus::Error, 'org.bluez.Error.NotPermitted')
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB', described_class::DEVICE_INTERFACE)
        .and_return(device_proxy)

      expect { adapter.connect('AA:BB') }
        .to raise_error(BlueRuvia::Errors::SecurityError, /Failed to connect/)
    end
  end

  describe '#disconnect' do
    it 'disconnects from the device and unsubscribes property changes' do
      allow(signal_handler).to receive(:subscribe).and_return('device-subscription')
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB', described_class::DEVICE_INTERFACE)
        .and_return(device_proxy)
      adapter.connect('AA:BB')

      adapter.disconnect('AA:BB')

      expect(device_proxy).to have_received(:Disconnect)
      expect(signal_handler).to have_received(:unsubscribe).with('device-subscription')
    end
  end

  describe 'disconnection callbacks' do
    it 'invokes the callback when BlueZ reports a remote disconnect' do
      subscription_block = nil
      allow(signal_handler).to receive(:subscribe) do |_path, _interface, _signal_name, **_options, &block|
        subscription_block = block
        'device-subscription'
      end
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB', described_class::DEVICE_INTERFACE)
        .and_return(device_proxy)

      events = []
      adapter.register_disconnection_callback('AA:BB') { events << :disconnected }
      adapter.connect('AA:BB')
      expect { subscription_block.call([described_class::DEVICE_INTERFACE, { 'ServicesResolved' => true }, []]) }
        .not_to raise_error
      subscription_block.call([described_class::DEVICE_INTERFACE, { 'Connected' => false }, []])

      expect(events).to eq([:disconnected])
    end
  end

  describe '#discover_characteristics' do
    it 'returns characteristics scoped to the requested service' do
      characteristics = adapter.discover_characteristics('AA:BB', 'heart_rate')

      expect(characteristics).to eq([
                                      {
                                        uuid: '00002a37-0000-1000-8000-00805f9b34fb',
                                        properties: {
                                          broadcast: false,
                                          read: true,
                                          write_without_response: false,
                                          write: false,
                                          notify: true,
                                          indicate: false,
                                          authenticated_signed_writes: false,
                                          extended_properties: false
                                        }
                                      }
                                    ])
    end
  end

  describe '#discover_included_services' do
    it 'returns included services for the requested service' do
      services = adapter.discover_included_services('AA:BB', 'heart_rate')

      expect(services).to eq([
                               {
                                 uuid: '0000180f-0000-1000-8000-00805f9b34fb',
                                 primary: true
                               }
                             ])
    end
  end

  describe '#read_characteristic' do
    it 'reads the characteristic value through D-Bus' do
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB/service0001/char0001', described_class::CHARACTERISTIC_INTERFACE)
        .and_return(characteristic_proxy)

      expect(adapter.read_characteristic('AA:BB', 'heart_rate', 'heart_rate_measurement')).to eq([1, 2, 3].pack('C*'))
    end

    it 'maps unsupported D-Bus errors to NotSupportedError' do
      allow(characteristic_proxy).to receive(:ReadValue).and_raise(DBus::Error, 'org.bluez.Error.NotSupported')
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB/service0001/char0001', described_class::CHARACTERISTIC_INTERFACE)
        .and_return(characteristic_proxy)

      expect { adapter.read_characteristic('AA:BB', 'heart_rate', 'heart_rate_measurement') }
        .to raise_error(BlueRuvia::Errors::NotSupportedError, /Failed to read characteristic/)
    end
  end

  describe '#write_characteristic' do
    it 'writes the characteristic value through D-Bus' do
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB/service0001/char0001', described_class::CHARACTERISTIC_INTERFACE)
        .and_return(characteristic_proxy)

      adapter.write_characteristic(
        'AA:BB',
        'heart_rate',
        'heart_rate_measurement',
        [9].pack('C*'),
        with_response: false
      )

      expect(characteristic_proxy).to have_received(:WriteValue).with([9], { 'type' => 'command' })
    end
  end

  describe '#subscribe_characteristic' do
    it 'subscribes to notifications and forwards value updates' do
      subscription_callback = nil
      allow(signal_handler).to receive(:subscribe) do |_path, _interface, _signal_name, **_options, &block|
        subscription_callback = block
        'notification-subscription'
      end
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB/service0001/char0001', described_class::CHARACTERISTIC_INTERFACE)
        .and_return(characteristic_proxy)
      values = []

      adapter.subscribe_characteristic('AA:BB', 'heart_rate', 'heart_rate_measurement') { |value| values << value }
      subscription_callback.call([described_class::CHARACTERISTIC_INTERFACE, { 'Value' => [7, 8] }, {}])

      expect(characteristic_proxy).to have_received(:StartNotify)
      expect(values).to eq([[7, 8].pack('C*')])
    end

    it 'rolls back the local signal subscription when StartNotify fails' do
      allow(signal_handler).to receive(:subscribe).and_return('notification-subscription')
      failing_proxy = double('CharacteristicProxy', StartNotify: nil)
      allow(failing_proxy).to receive(:StartNotify).and_raise(DBus::Error, 'boom')
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB/service0001/char0001', described_class::CHARACTERISTIC_INTERFACE)
        .and_return(failing_proxy)

      expect { adapter.subscribe_characteristic('AA:BB', 'heart_rate', 'heart_rate_measurement') { nil } }
        .to raise_error(BlueRuvia::Errors::NetworkError, /Failed to subscribe/)
      expect(signal_handler).to have_received(:unsubscribe).with('notification-subscription')
    end
  end

  describe '#unsubscribe_characteristic' do
    it 'stops notification and removes the signal subscription' do
      allow(signal_handler).to receive(:subscribe).and_return('notification-subscription')
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB/service0001/char0001', described_class::CHARACTERISTIC_INTERFACE)
        .and_return(characteristic_proxy)
      nil_callback = proc {}
      adapter.subscribe_characteristic('AA:BB', 'heart_rate', 'heart_rate_measurement', &nil_callback)

      adapter.unsubscribe_characteristic('AA:BB', 'heart_rate', 'heart_rate_measurement')

      expect(characteristic_proxy).to have_received(:StopNotify)
      expect(signal_handler).to have_received(:unsubscribe).with('notification-subscription')
    end

    it 'removes the local signal subscription when StopNotify fails' do
      allow(signal_handler).to receive(:subscribe).and_return('notification-subscription')
      failing_proxy = double('CharacteristicProxy', StartNotify: nil, StopNotify: nil)
      allow(failing_proxy).to receive(:StopNotify).and_raise(DBus::Error, 'boom')
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB/service0001/char0001', described_class::CHARACTERISTIC_INTERFACE)
        .and_return(failing_proxy)
      adapter.subscribe_characteristic('AA:BB', 'heart_rate', 'heart_rate_measurement') { nil }

      expect { adapter.unsubscribe_characteristic('AA:BB', 'heart_rate', 'heart_rate_measurement') }
        .to raise_error(BlueRuvia::Errors::NetworkError, /Failed to unsubscribe/)
      expect(signal_handler).to have_received(:unsubscribe).with('notification-subscription')
    end
  end

  describe '#discover_descriptors' do
    it 'returns descriptors scoped to the requested characteristic' do
      descriptors = adapter.discover_descriptors('AA:BB', 'heart_rate', 'heart_rate_measurement')

      expect(descriptors).to eq([{ uuid: '00002902-0000-1000-8000-00805f9b34fb' }])
    end
  end

  describe '#read_descriptor' do
    it 'reads descriptor values through D-Bus' do
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB/service0001/char0001/desc0001', described_class::DESCRIPTOR_INTERFACE)
        .and_return(descriptor_proxy)

      expect(adapter.read_descriptor('AA:BB', 'heart_rate', 'heart_rate_measurement', '2902')).to eq([4, 5].pack('C*'))
    end
  end

  describe '#write_descriptor' do
    it 'writes descriptor values through D-Bus' do
      allow(dbus_connection).to receive(:proxy)
        .with('/org/bluez/hci0/dev_AA_BB/service0001/char0001/desc0001', described_class::DESCRIPTOR_INTERFACE)
        .and_return(descriptor_proxy)

      adapter.write_descriptor('AA:BB', 'heart_rate', 'heart_rate_measurement', '2902', [6].pack('C*'))

      expect(descriptor_proxy).to have_received(:WriteValue).with([6], {})
    end
  end
end

# rubocop:enable RSpec/MultipleMemoizedHelpers, RSpec/MultipleExpectations, RSpec/ExampleLength, RSpec/VerifiedDoubles
