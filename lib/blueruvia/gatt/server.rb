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
        raise Errors::NotSupportedError, 'No adapter available' unless adapter

        adapter.connect(device.address)
        device.send(:mark_connected!)
        self
      end

      # @return [void]
      # @raise [Errors::NotSupportedError] if no adapter is available
      def disconnect
        raise Errors::NotSupportedError, 'No adapter available' unless adapter

        adapter.disconnect(device.address)
        device.send(:mark_disconnected!)
        device.emit(:gatt_server_disconnected, device)
        device.emit(:disconnected, device)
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

        filter_and_build_services(uuid)
      end

      private

      def adapter
        device.send(:adapter)
      end

      def ensure_connected!
        raise Errors::InvalidStateError, 'Device is not connected' unless connected?
      end

      def filter_and_build_services(uuid)
        canonical = uuid ? UUID.canonical(uuid) : nil
        adapter.discover_services(device.address)
               .select { |s| s[:primary] }
               .select { |s| canonical.nil? || s[:uuid] == canonical }
               .map { |s| Service.new(uuid: s[:uuid], device: device, primary: s[:primary]) }
      end
    end
  end
end
