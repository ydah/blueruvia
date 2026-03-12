# frozen_string_literal: true

# Device Scanner Example
#
# This script scans for nearby BLE devices and displays their information.
#
# Usage:
#   ruby examples/device_scanner.rb
#
# Requirements:
#   - Linux with BlueZ 5.50+

require 'blueruvia'

BlueRuvia.configure do |config|
  config.scan_timeout = 10
end

puts 'Scanning for BLE devices (10 seconds)...'
puts

device = BlueRuvia::Bluetooth.request_device(
  accept_all_devices: true
)

puts 'Found device:'
puts "  Name:    #{device.name || '(unknown)'}"
puts "  Address: #{device.address}"
puts

puts 'Scan complete.'
