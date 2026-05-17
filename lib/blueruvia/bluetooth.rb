# frozen_string_literal: true

module BlueRuvia
  class Bluetooth # rubocop:disable Metrics/ClassLength
    class << self
      include Events::Emitter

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
        start_scanning!
        discovered = adapter.start_scan(
          filters: options.filters || [],
          timeout: BlueRuvia.configuration.scan_timeout
        ) do |device_info|
          emit_device_found(device_info)
        end

        device = select_device(Array(discovered), options)
        raise Errors::TimeoutError, 'No device found matching the filters' unless device

        device.send(:grant_services!, options.allowed_services)
        device
      ensure
        stop_scanning!
      end

      # @param filters [Array<Hash>]
      # @param timeout [Integer]
      # @return [Array<Device>]
      def scan(filters: [], timeout: BlueRuvia.configuration.scan_timeout)
        options = scan_options(filters)

        start_scanning!
        discovered = adapter.start_scan(
          filters: options&.filters || [],
          timeout: timeout
        ) do |device_info|
          emit_device_found(device_info, allowed_services: nil) if scan_match?(device_info, options)
        end

        Array(discovered).filter_map do |device_info|
          build_device(device_info, allowed_services: nil) if scan_match?(device_info, options)
        end
      ensure
        stop_scanning!
      end

      # @return [void]
      def stop_scan
        stop_scanning!
      end

      # @return [Array<Device>]
      def devices = (@devices ||= [])

      # @return [Array<Device>]
      def get_devices = known_devices # rubocop:disable Naming/AccessorMethodName

      # @return [Boolean]
      def scanning? = @scanning || false

      # @return [void]
      def reset!
        @adapter&.close if @adapter.respond_to?(:close)
        @adapter = nil
        @devices = nil
        @known_devices = nil
        @scanning = false
        remove_instance_variable(:@event_listeners) if instance_variable_defined?(:@event_listeners)
        remove_instance_variable(:@listeners_mutex) if instance_variable_defined?(:@listeners_mutex)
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
          require_relative 'adapters/core_bluetooth'
          Adapters::CoreBluetooth.new
        else
          raise Errors::AdapterNotFoundError, 'No suitable Bluetooth adapter found'
        end
      end

      def start_scanning!
        @scanning = true
        emit(:scan_started)
      end

      def stop_scanning!
        return unless @scanning

        adapter&.stop_scan
        @scanning = false
        emit(:scan_stopped)
      rescue Errors::BlueRuviaError
        @scanning = false
        emit(:scan_stopped)
      end

      def scan_options(filters)
        return nil if filters.nil? || filters.empty?

        RequestDeviceOptions.new(filters: filters)
      end

      def scan_match?(device_info, options)
        options.nil? || options.matches?(device_info)
      end

      def emit_device_found(device_info, allowed_services: [])
        emit(:device_found, build_device(device_info, allowed_services: allowed_services))
      end

      def select_device(discovered, options)
        matches = discovered.filter_map { |device_info| selectable_device(device_info, options) }
        matches.empty? ? nil : select_with_strategy(matches)
      end

      def build_device(info, allowed_services: [])
        existing_device = find_device(info[:address])
        return update_device(existing_device, info, allowed_services) if existing_device

        device = Device.new(
          id: info[:address],
          name: info[:name],
          address: info[:address],
          adapter: adapter,
          allowed_services: allowed_services
        )
        devices << device
        update_device(device, info, allowed_services)
      end

      def update_device(device, info, allowed_services)
        apply_service_access(device, allowed_services)
        device.send(
          :update_advertisement_data!,
          name: info[:name],
          rssi: info[:rssi],
          service_uuids: info[:services],
          manufacturer_data: info[:manufacturer_data]
        )
        device
      end

      def apply_service_access(device, allowed_services)
        device.send(:grant_all_services!) if allowed_services.nil?
      end

      def selectable_device(info, options)
        return unless options.matches?(info)

        find_device(info[:address]) || build_device(info)
      end

      def find_device(address)
        devices.find { |device| device.address == address }
      end

      def select_with_strategy(matches)
        strategy = BlueRuvia.configuration.device_selector

        case strategy
        when :first
          matches.first
        when :strongest
          matches.max_by { |device| device.rssi || -Float::INFINITY }
        when Proc
          strategy.call(matches)
        else
          raise Errors::BlueRuviaError, "Unknown device selector: #{strategy.inspect}"
        end
      end

      def remember_device(device)
        known_device = known_devices.find { |existing| existing.address == device.address }
        return known_device || device if known_device

        known_devices << device
        device
      end

      def forget_device(device)
        known_devices.delete_if { |known_device| known_device.address == device.address }
        devices.delete_if { |known_device| known_device.address == device.address }
        device
      end

      def known_devices = (@known_devices ||= [])
    end
  end
end
