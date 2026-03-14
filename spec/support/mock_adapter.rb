# frozen_string_literal: true

module BlueRuvia
  module Adapters
    class Mock < Base
      attr_accessor :devices, :services, :characteristics, :included_services, :descriptors

      def initialize
        super
        @devices = []
        @services = {}
        @characteristics = {}
        @included_services = {}
        @descriptors = {}
        @connected_devices = Set.new
        @notifications = {}
        @characteristic_values = {}
        @descriptor_values = {}
        @disconnection_callbacks = {}
      end

      def start_scan(filters: [], timeout: 10) # rubocop:disable Lint/UnusedMethodArgument
        @devices.each { |device| yield(device) if block_given? }
        @devices.dup
      end

      def stop_scan; end

      def connect(device_address)
        @connected_devices.add(device_address)
      end

      def disconnect(device_address)
        @connected_devices.delete(device_address)
      end

      def register_disconnection_callback(device_address, &callback)
        @disconnection_callbacks[device_address] = callback
      end

      def unregister_disconnection_callback(device_address)
        @disconnection_callbacks.delete(device_address)
      end

      def connected?(device_address)
        @connected_devices.include?(device_address)
      end

      def discover_services(device_address)
        @services[device_address] || []
      end

      def discover_characteristics(_device_address, service_uuid)
        @characteristics[service_uuid] || []
      end

      def discover_included_services(_device_address, service_uuid)
        @included_services[service_uuid] || []
      end

      def read_characteristic(_device_address, _service_uuid, char_uuid)
        @characteristic_values[char_uuid] || ''
      end

      def write_characteristic(_device_address, _service_uuid, char_uuid, data, with_response: true) # rubocop:disable Lint/UnusedMethodArgument
        @characteristic_values[char_uuid] = data
      end

      def subscribe_characteristic(_device_address, _service_uuid, char_uuid, &callback)
        @notifications[char_uuid] = callback
      end

      def unsubscribe_characteristic(_device_address, _service_uuid, char_uuid)
        @notifications.delete(char_uuid)
      end

      def discover_descriptors(_device_address, _service_uuid, char_uuid)
        @descriptors[char_uuid] || []
      end

      def read_descriptor(_device_address, _service_uuid, _char_uuid, descriptor_uuid)
        @descriptor_values[descriptor_uuid] || ''
      end

      def write_descriptor(_device_address, _service_uuid, _char_uuid, descriptor_uuid, data)
        @descriptor_values[descriptor_uuid] = data
      end

      def set_characteristic_value(char_uuid, value)
        @characteristic_values[char_uuid] = value
      end

      def set_descriptor_value(descriptor_uuid, value)
        @descriptor_values[descriptor_uuid] = value
      end

      def simulate_notification(char_uuid, value)
        callback = @notifications[char_uuid]
        callback&.call(value)
      end

      def simulate_disconnection(device_address)
        @connected_devices.delete(device_address)
        @disconnection_callbacks[device_address]&.call
      end
    end
  end
end
