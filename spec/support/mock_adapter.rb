# frozen_string_literal: true

module BlueRuvia
  module Adapters
    class Mock < Base # rubocop:disable Metrics/ClassLength
      attr_accessor :devices, :services, :characteristics, :included_services, :descriptors

      def initialize
        super
        initialize_fixtures
        initialize_runtime_state
      end

      def initialize_fixtures
        @devices = []
        @services = {}
        @characteristics = {}
        @included_services = {}
        @descriptors = {}
      end

      def initialize_runtime_state
        @connected_devices = Set.new
        @notifications = {}
        @characteristic_values = {}
        @descriptor_values = {}
        @disconnection_callbacks = {}
        @operation_failures = Hash.new { |failures, operation| failures[operation] = [] }
        @operation_delays = Hash.new { |delays, operation| delays[operation] = [] }
      end

      def fail_next!(operation, error)
        @operation_failures[operation.to_sym] << error
      end

      def delay_next!(operation, seconds)
        @operation_delays[operation.to_sym] << seconds
      end

      def start_scan(filters: [], timeout: 10) # rubocop:disable Lint/UnusedMethodArgument
        prepare_operation!(:start_scan)
        matching_devices = filter_devices(filters)
        matching_devices.each { |device| yield(device) if block_given? }
        matching_devices.dup
      end

      def stop_scan; end

      def connect(device_address)
        prepare_operation!(:connect)
        @connected_devices.add(device_address)
      end

      def disconnect(device_address)
        prepare_operation!(:disconnect)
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
        prepare_operation!(:discover_services)
        @services[device_address] || []
      end

      def discover_characteristics(_device_address, service_uuid)
        prepare_operation!(:discover_characteristics)
        @characteristics[service_uuid] || []
      end

      def discover_included_services(_device_address, service_uuid)
        prepare_operation!(:discover_included_services)
        @included_services[service_uuid] || []
      end

      def read_characteristic(_device_address, _service_uuid, char_uuid)
        prepare_operation!(:read_characteristic)
        @characteristic_values[char_uuid] || ''
      end

      def write_characteristic(_device_address, _service_uuid, char_uuid, data, with_response: true) # rubocop:disable Lint/UnusedMethodArgument
        prepare_operation!(:write_characteristic)
        @characteristic_values[char_uuid] = data
      end

      def subscribe_characteristic(_device_address, _service_uuid, char_uuid, &callback)
        prepare_operation!(:subscribe_characteristic)
        @notifications[char_uuid] = callback
      end

      def unsubscribe_characteristic(_device_address, _service_uuid, char_uuid)
        prepare_operation!(:unsubscribe_characteristic)
        @notifications.delete(char_uuid)
      end

      def discover_descriptors(_device_address, _service_uuid, char_uuid)
        prepare_operation!(:discover_descriptors)
        @descriptors[char_uuid] || []
      end

      def read_descriptor(_device_address, _service_uuid, _char_uuid, descriptor_uuid)
        prepare_operation!(:read_descriptor)
        @descriptor_values[descriptor_uuid] || ''
      end

      def write_descriptor(_device_address, _service_uuid, _char_uuid, descriptor_uuid, data)
        prepare_operation!(:write_descriptor)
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

      private

      def prepare_operation!(operation)
        error = @operation_failures[operation].shift
        raise error if error

        delay = @operation_delays[operation].shift
        sleep(delay) if delay
      end

      def filter_devices(filters)
        filter_list = Array(filters)
        return @devices if filter_list.empty?

        options = RequestDeviceOptions.new(filters: filter_list)
        @devices.select { |device| options.matches?(device) }
      end
    end
  end
end
