# frozen_string_literal: true

# Heart Rate Monitor Example
#
# This script connects to a BLE heart rate monitor and prints heart rate readings.
#
# Usage:
#   ruby examples/heart_rate_monitor.rb
#
# Requirements:
#   - Linux with BlueZ 5.50+
#   - A BLE heart rate monitor within range

require 'blueruvia'

BlueRuvia.configure do |config|
  config.scan_timeout = 10
  config.log_level = :info
end

puts 'Scanning for heart rate monitors...'

device = BlueRuvia::Bluetooth.request_device(
  filters: [{ services: ['heart_rate'] }]
)

puts "Found: #{device.name} (#{device.address})"
puts 'Connecting...'

device.gatt.connect
puts 'Connected!'

service = device.gatt.get_primary_service('heart_rate')
char = service.get_characteristic('heart_rate_measurement')

char.on(:value_changed) do |value|
  heart_rate = value.unpack1('xC')
  puts "Heart Rate: #{heart_rate} bpm"
end

puts 'Starting notifications (30 seconds)...'
char.start_notifications
sleep(30)

puts 'Stopping...'
char.stop_notifications
device.gatt.disconnect
puts 'Done.'
