# frozen_string_literal: true

# Battery Reader Example
#
# This script connects to a BLE device and reads its battery level.
#
# Usage:
#   ruby examples/battery_reader.rb
#
# Requirements:
#   - Linux with BlueZ 5.50+
#   - A BLE device with Battery Service within range

require 'blueruvia'

puts 'Scanning for devices with battery service...'

device = BlueRuvia::Bluetooth.request_device(
  filters: [{ services: ['battery_service'] }]
)

puts "Found: #{device.name} (#{device.address})"
puts 'Connecting...'

device.gatt.connect
puts 'Connected!'

service = device.gatt.get_primary_service('battery_service')
char = service.get_characteristic('battery_level')

value = char.read_value
battery_level = value.unpack1('C')
puts "Battery Level: #{battery_level}%"

device.gatt.disconnect
puts 'Done.'
