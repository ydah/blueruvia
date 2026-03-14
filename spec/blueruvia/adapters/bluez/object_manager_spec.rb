# frozen_string_literal: true

# rubocop:disable RSpec/VerifiedDoubles
require 'blueruvia/adapters/bluez'

RSpec.describe BlueRuvia::Adapters::BlueZ::ObjectManager do
  subject(:object_manager) { described_class.new(dbus_connection) }

  let(:dbus_connection) { instance_double(BlueRuvia::Adapters::BlueZ::DBusConnection) }
  let(:proxy) { double('ObjectManagerProxy') }
  let(:managed_objects) do
    {
      '/org/bluez/hci0/dev_AA_BB' => {
        'org.bluez.Device1' => { 'Address' => 'AA:BB' }
      },
      '/org/bluez/hci0/dev_AA_BB/service0001' => {
        'org.bluez.GattService1' => { 'UUID' => '0000180d-0000-1000-8000-00805f9b34fb' }
      }
    }
  end

  before do
    allow(dbus_connection).to receive(:proxy)
      .with('/', described_class::OBJECT_MANAGER_INTERFACE)
      .and_return(proxy)
    allow(proxy).to receive(:GetManagedObjects).and_return([managed_objects])
  end

  describe '#managed_objects' do
    it 'returns all managed objects from D-Bus' do
      expect(object_manager.managed_objects).to eq(managed_objects)
    end
  end

  describe '#find_objects_by_interface' do
    it 'filters objects by interface name' do
      expect(object_manager.find_objects_by_interface('org.bluez.GattService1')).to eq(
        '/org/bluez/hci0/dev_AA_BB/service0001' => {
          'org.bluez.GattService1' => { 'UUID' => '0000180d-0000-1000-8000-00805f9b34fb' }
        }
      )
    end
  end

  describe '#find_device_objects' do
    it 'returns objects scoped under the device path' do
      expect(object_manager.find_device_objects('/org/bluez/hci0', 'AA:BB')).to eq(
        '/org/bluez/hci0/dev_AA_BB' => {
          'org.bluez.Device1' => { 'Address' => 'AA:BB' }
        },
        '/org/bluez/hci0/dev_AA_BB/service0001' => {
          'org.bluez.GattService1' => { 'UUID' => '0000180d-0000-1000-8000-00805f9b34fb' }
        }
      )
    end
  end
end

# rubocop:enable RSpec/VerifiedDoubles
