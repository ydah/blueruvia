# frozen_string_literal: true

module BlueRuvia
  module GATT
    class Server
      attr_reader :device

      # @param device [Device]
      def initialize(device:)
        @device = device
      end

      # @return [self]
      # @raise [Errors::NotSupportedError] if no adapter is available
      def connect
        perform_connect
        return self unless block_given?

        begin
          yield(self)
        ensure
          disconnect if connected?
        end
      end

      # @return [void]
      # @raise [Errors::NotSupportedError] if no adapter is available
      def disconnect
        current_adapter = adapter_or_raise

        current_adapter.disconnect(device.address)
        current_adapter.unregister_disconnection_callback(device.address)
        device.send(:handle_disconnection!)
      end

      # @return [Boolean]
      def connected?
        device.connected?
      end

      # @param uuid [String] service UUID or name
      # @return [GATT::Service]
      # @raise [Errors::NotFoundError]
      def get_primary_service(uuid)
        services = get_primary_services(uuid)
        raise Errors::NotFoundError, "Service not found: #{uuid}" if services.empty?

        services.first
      end

      # @param uuid [String, nil] optional UUID filter
      # @return [Array<GATT::Service>]
      def get_primary_services(uuid = nil)
        ensure_connected!
        raise Errors::NotSupportedError, 'No adapter available' unless adapter

        ensure_service_access!(uuid) if uuid

        filter_and_build_services(uuid)
      end

      private

      def adapter
        device.send(:adapter)
      end

      def adapter_or_raise
        adapter || raise(Errors::NotSupportedError, 'No adapter available')
      end

      def register_disconnection_handler(current_adapter)
        current_adapter.register_disconnection_callback(device.address) do
          device.send(:handle_disconnection!)
        end
      end

      def ensure_connected!
        raise Errors::InvalidStateError, 'Device is not connected' unless connected?
      end

      def perform_connect
        current_adapter = adapter_or_raise

        register_disconnection_handler(current_adapter)
        current_adapter.connect(device.address)
        device.send(:mark_connected!)
        BlueRuvia::Bluetooth.send(:remember_device, device)
        self
      rescue StandardError
        current_adapter&.unregister_disconnection_callback(device.address)
        raise
      end

      def filter_and_build_services(uuid)
        canonical = uuid ? UUID.canonical(uuid) : nil
        accessible_primary_services
          .select { |service| canonical.nil? || service[:uuid] == canonical }
          .map { |service| Service.new(uuid: service[:uuid], device: device, primary: service[:primary]) }
      end

      def accessible_primary_services
        services = adapter.discover_services(device.address).select { |service| service[:primary] }
        device.send(:restrict_services, services)
      end

      def ensure_service_access!(uuid)
        return if device.send(:allowed_service?, uuid)

        raise Errors::SecurityError, "Service not allowed by request_device options: #{uuid}"
      end
    end
  end
end
