# frozen_string_literal: true

RSpec.describe BlueRuvia::Bluetooth do
  let(:mock_adapter) { BlueRuvia::Adapters::Mock.new }

  before do
    described_class.reset!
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

      it 'exposes advertised service UUIDs on the selected device' do
        device = described_class.request_device(filters: [{ services: ['heart_rate'] }])

        expect(device.service_uuids).to eq(['0000180d-0000-1000-8000-00805f9b34fb'])
        expect(device.last_seen_at).to be_a(Time)
      end
    end

    context 'with optional services' do
      before do
        mock_adapter.devices = [
          {
            address: 'AA:BB:CC:DD:EE:FF',
            name: 'Combo',
            services: %w[
              0000180d-0000-1000-8000-00805f9b34fb
              0000180f-0000-1000-8000-00805f9b34fb
            ]
          }
        ]
        mock_adapter.services['AA:BB:CC:DD:EE:FF'] = [
          { uuid: '0000180d-0000-1000-8000-00805f9b34fb', primary: true },
          { uuid: '0000180f-0000-1000-8000-00805f9b34fb', primary: true }
        ]
      end

      it 'allows access to filtered and optional services' do
        device = described_class.request_device(
          filters: [{ services: ['heart_rate'] }],
          optional_services: ['battery_service']
        )
        device.gatt.connect

        expect(device.gatt.get_primary_services.map(&:uuid)).to eq(
          %w[
            0000180d-0000-1000-8000-00805f9b34fb
            0000180f-0000-1000-8000-00805f9b34fb
          ]
        )
        expect(device.gatt.get_primary_service('battery_service').uuid)
          .to eq('0000180f-0000-1000-8000-00805f9b34fb')
      end

      it 'rejects access to services that were not requested' do
        device = described_class.request_device(filters: [{ services: ['heart_rate'] }])
        device.gatt.connect

        expect { device.gatt.get_primary_service('battery_service') }
          .to raise_error(BlueRuvia::Errors::SecurityError, /Service not allowed/)
      end
    end

    context 'with strongest device selector' do
      before do
        BlueRuvia.configure { |config| config.device_selector = :strongest }
        mock_adapter.devices = [
          { address: 'AA:BB:CC:DD:EE:01', name: 'Weak', rssi: -80, services: [] },
          { address: 'AA:BB:CC:DD:EE:02', name: 'Strong', rssi: -30, services: [] }
        ]
      end

      it 'returns the strongest matching device' do
        device = described_class.request_device(accept_all_devices: true)
        expect(device.address).to eq('AA:BB:CC:DD:EE:02')
      end
    end

    context 'with custom device selector' do
      let(:selected_classes) { [] }

      before do
        BlueRuvia.configure do |config|
          config.device_selector = lambda do |devices|
            selected_classes.concat(devices.map(&:class))
            devices.max_by(&:rssi)
          end
        end
        mock_adapter.devices = [
          { address: 'AA:BB:CC:DD:EE:01', name: 'Weak', rssi: -80, services: [] },
          { address: 'AA:BB:CC:DD:EE:02', name: 'Strong', rssi: -30, services: [] }
        ]
      end

      it 'passes Device instances to the selector block' do
        device = described_class.request_device(accept_all_devices: true)

        expect(selected_classes).to eq([BlueRuvia::Device, BlueRuvia::Device])
        expect(device.address).to eq('AA:BB:CC:DD:EE:02')
      end
    end

    context 'with scan events' do
      before do
        mock_adapter.devices = [
          { address: 'AA:BB:CC:DD:EE:FF', name: 'TestDevice', services: [] }
        ]
      end

      it 'emits scan lifecycle and device discovery events' do
        events = []

        described_class.on(:scan_started) { events << :scan_started }
        described_class.on(:device_found) { |device| events << [:device_found, device.address] }
        described_class.on(:scan_stopped) { events << :scan_stopped }

        described_class.request_device(accept_all_devices: true)

        expect(events).to eq([:scan_started,
                              [:device_found, 'AA:BB:CC:DD:EE:FF'],
                              :scan_stopped])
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

  describe '.scan' do
    before do
      mock_adapter.devices = [
        {
          address: 'AA:BB:CC:DD:EE:01',
          name: 'Heart',
          services: ['0000180d-0000-1000-8000-00805f9b34fb']
        },
        {
          address: 'AA:BB:CC:DD:EE:02',
          name: 'Battery',
          services: ['0000180f-0000-1000-8000-00805f9b34fb']
        }
      ]
    end

    it 'returns all discovered devices without applying a selector' do
      devices = described_class.scan

      expect(devices.map(&:address)).to eq(%w[AA:BB:CC:DD:EE:01 AA:BB:CC:DD:EE:02])
    end

    it 'filters returned devices when filters are provided' do
      devices = described_class.scan(filters: [{ services: ['heart_rate'] }])

      expect(devices.map(&:name)).to eq(['Heart'])
    end

    it 'returns devices with unrestricted GATT service access' do
      mock_adapter.services['AA:BB:CC:DD:EE:01'] = [
        { uuid: '0000180d-0000-1000-8000-00805f9b34fb', primary: true },
        { uuid: '0000180f-0000-1000-8000-00805f9b34fb', primary: true }
      ]

      device = described_class.scan(filters: [{ services: ['heart_rate'] }]).first
      device.gatt.connect

      expect(device.gatt.get_primary_service('battery_service').uuid)
        .to eq('0000180f-0000-1000-8000-00805f9b34fb')
    end

    it 'emits scan devices with unrestricted GATT service access' do
      accessible_services = []
      mock_adapter.services['AA:BB:CC:DD:EE:01'] = [
        { uuid: '0000180d-0000-1000-8000-00805f9b34fb', primary: true },
        { uuid: '0000180f-0000-1000-8000-00805f9b34fb', primary: true }
      ]
      described_class.on(:device_found) do |device|
        next unless device.address == 'AA:BB:CC:DD:EE:01'

        device.gatt.connect
        accessible_services << device.gatt.get_primary_service('battery_service').uuid
      end

      described_class.scan(filters: [{ services: ['heart_rate'] }])

      expect(accessible_services).to eq(['0000180f-0000-1000-8000-00805f9b34fb'])
    end

    it 'emits scan lifecycle and matching device discovery events' do
      events = []
      described_class.on(:scan_started) { events << :scan_started }
      described_class.on(:device_found) { |device| events << [:device_found, device.address] }
      described_class.on(:scan_stopped) { events << :scan_stopped }

      described_class.scan(filters: [{ name: 'Battery' }])

      expect(events).to eq([
                             :scan_started,
                             [:device_found, 'AA:BB:CC:DD:EE:02'],
                             :scan_stopped
                           ])
    end
  end

  describe '.stop_scan' do
    it 'stops an active adapter scan' do
      allow(mock_adapter).to receive(:stop_scan)
      described_class.send(:start_scanning!)

      described_class.stop_scan

      expect(mock_adapter).to have_received(:stop_scan)
      expect(described_class).not_to be_scanning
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

  describe '.get_devices' do
    it 'returns only devices that have connected before' do
      mock_adapter.devices = [{ address: 'AA:BB:CC:DD:EE:FF', name: 'Test', services: [] }]
      device = described_class.request_device(accept_all_devices: true)

      expect(described_class.get_devices).to eq([])

      device.gatt.connect

      expect(described_class.get_devices).to eq([device])
    end

    it 'does not duplicate remembered devices across reconnects' do
      mock_adapter.devices = [{ address: 'AA:BB:CC:DD:EE:FF', name: 'Test', services: [] }]
      device = described_class.request_device(accept_all_devices: true)

      2.times do
        device.gatt.connect
        device.gatt.disconnect
      end

      expect(described_class.get_devices).to eq([device])
    end

    it 'excludes devices after they are forgotten' do
      mock_adapter.devices = [{ address: 'AA:BB:CC:DD:EE:FF', name: 'Test', services: [] }]
      device = described_class.request_device(accept_all_devices: true)
      device.gatt.connect

      device.forget!

      expect(described_class.get_devices).to eq([])
      expect(described_class.devices).to eq([])
    end
  end

  describe '.scanning?' do
    it 'returns false when not scanning' do
      expect(described_class).not_to be_scanning
    end
  end
end
