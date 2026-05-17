# frozen_string_literal: true

module BlueRuvia
  module GATT
    class Service
      attr_reader :uuid, :device

      # @param uuid [String]
      # @param primary [Boolean]
      # @param device [Device]
      def initialize(uuid:, device:, primary: true)
        @uuid = uuid
        @primary = primary
        @device = device
      end

      # @return [Boolean]
      def primary?
        @primary
      end

      # @param uuid [String] characteristic UUID or name
      # @return [GATT::Characteristic]
      # @raise [Errors::NotFoundError]
      def get_characteristic(uuid)
        chars = get_characteristics(uuid)
        raise Errors::NotFoundError, "Characteristic not found: #{uuid}" if chars.empty?

        chars.first
      end

      # @param uuid [String, nil] optional UUID filter
      # @return [Array<GATT::Characteristic>]
      def get_characteristics(uuid = nil)
        ensure_adapter!
        ensure_connected!
        ensure_service_access!(@uuid)

        canonical = uuid ? UUID.canonical(uuid) : nil
        raw_chars = adapter.discover_characteristics(device.address, @uuid)

        raw_chars
          .select { |c| canonical.nil? || c[:uuid] == canonical }
          .map { |c| build_characteristic(c) }
      end

      # @param uuid [String]
      # @return [GATT::Service]
      # @raise [Errors::NotFoundError]
      def get_included_service(uuid)
        services = get_included_services(uuid)
        raise Errors::NotFoundError, "Included service not found: #{uuid}" if services.empty?

        services.first
      end

      # @param uuid [String, nil]
      # @return [Array<GATT::Service>]
      def get_included_services(uuid = nil)
        ensure_adapter!
        ensure_connected!
        ensure_service_access!(@uuid)
        ensure_service_access!(uuid) if uuid

        filter_included_services(uuid).map do |service|
          self.class.new(
            uuid: service[:uuid],
            device: device,
            primary: service.fetch(:primary, false)
          )
        end
      end

      private

      def adapter
        device.send(:adapter)
      end

      def ensure_adapter!
        raise Errors::NotSupportedError, 'No adapter available' unless adapter
      end

      def ensure_connected!
        raise Errors::InvalidStateError, 'Device is not connected' unless device.connected?
      end

      def build_characteristic(raw)
        Characteristic.new(
          uuid: raw[:uuid],
          service: self,
          properties: CharacteristicProperties.new(**(raw[:properties] || {}))
        )
      end

      def filter_included_services(uuid)
        canonical = uuid ? UUID.canonical(uuid) : nil
        adapter.discover_included_services(device.address, @uuid)
               .then { |services| device.send(:restrict_services, services) }
               .select { |service| canonical.nil? || service[:uuid] == canonical }
      end

      def ensure_service_access!(uuid)
        return if device.send(:allowed_service?, uuid)

        raise Errors::SecurityError, "Service not allowed by request_device options: #{uuid}"
      end
    end
  end
end
