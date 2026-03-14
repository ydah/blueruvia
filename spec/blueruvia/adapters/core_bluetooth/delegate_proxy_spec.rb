# frozen_string_literal: true

require 'blueruvia/adapters/core_bluetooth'

# rubocop:disable RSpec/ExampleLength
RSpec.describe BlueRuvia::Adapters::CoreBluetooth::DelegateProxy do
  subject(:delegate_proxy) { described_class.new }

  describe '#dispatch' do
    it 'notifies scan listeners about discovered devices' do
      payloads = []
      delegate_proxy.subscribe_scan { |payload| payloads << payload }

      delegate_proxy.dispatch('name' => 'device_found', 'payload' => { 'address' => 'device-1' })

      expect(payloads).to eq([{ 'address' => 'device-1' }])
    end

    it 'only dispatches value changes to matching characteristic listeners' do
      matching = []
      non_matching = []

      delegate_proxy.subscribe_value_changed('device-1', 'heart_rate', 'heart_rate_measurement') do |payload|
        matching << payload
      end
      delegate_proxy.subscribe_value_changed('device-1', 'battery_service', 'battery_level') do |payload|
        non_matching << payload
      end

      delegate_proxy.dispatch(
        'name' => 'characteristic_value_changed',
        'payload' => {
          'device_address' => 'device-1',
          'service_uuid' => '0000180d-0000-1000-8000-00805f9b34fb',
          'characteristic_uuid' => '00002a37-0000-1000-8000-00805f9b34fb',
          'value' => 'AA=='
        }
      )

      expect(matching.size).to eq(1)
      expect(non_matching).to be_empty
    end

    it 'only dispatches disconnect events to matching device listeners' do
      matching = []
      non_matching = []

      delegate_proxy.subscribe_device_disconnected('device-1') { |payload| matching << payload }
      delegate_proxy.subscribe_device_disconnected('device-2') { |payload| non_matching << payload }

      delegate_proxy.dispatch(
        'name' => 'device_disconnected',
        'payload' => { 'device_address' => 'device-1' }
      )

      expect(matching).to eq([{ 'device_address' => 'device-1' }])
      expect(non_matching).to be_empty
    end
  end
end
# rubocop:enable RSpec/ExampleLength
