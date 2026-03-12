# frozen_string_literal: true

module BlueRuvia
  class Bluetooth
    class << self
      # @param filters [Array<Hash>, nil]
      # @param optional_services [Array<String>]
      # @param accept_all_devices [Boolean]
      # @return [Device]
      # @raise [Errors::TimeoutError]
      def request_device(filters: nil, optional_services: [], accept_all_devices: false)
        options = RequestDeviceOptions.new(
          filters: filters,
          optional_services: optional_services,
          accept_all_devices: accept_all_devices
        )

        @scanning = true
        discovered = adapter.start_scan(
          filters: build_scan_filters(options),
          timeout: BlueRuvia.configuration.scan_timeout
        )
        @scanning = false

        device_info = select_device(discovered, options)
        raise Errors::TimeoutError, 'No device found matching the filters' unless device_info

        build_device(device_info)
      end

      # @return [Array<Device>]
      def devices
        @devices ||= []
      end

      # @return [Boolean]
      def scanning?
        @scanning || false
      end

      # @return [void]
      def reset!
        @adapter = nil
        @devices = nil
        @scanning = false
      end

      private

      attr_writer :adapter

      def adapter
        @adapter ||= resolve_adapter
      end

      def resolve_adapter
        case BlueRuvia.configuration.resolve_adapter
        when :bluez
          require_relative 'adapters/bluez'
          Adapters::BlueZ.new
        when :core_bluetooth
          raise Errors::NotSupportedError, 'CoreBluetooth adapter is not yet implemented'
        else
          raise Errors::AdapterNotFoundError, 'No suitable Bluetooth adapter found'
        end
      end

      def build_scan_filters(options)
        return {} if options.accept_all_devices

        filter = options.filters&.first || {}
        { services: filter[:services] }.compact
      end

      def select_device(discovered, options)
        discovered.find { |d| options.matches?(d) }
      end

      def build_device(info)
        device = Device.new(
          id: info[:address],
          name: info[:name],
          address: info[:address],
          adapter: adapter
        )
        devices << device
        device
      end
    end
  end
end
