# frozen_string_literal: true

module BlueRuvia
  module GATT
    class Descriptor
      attr_reader :uuid, :characteristic
      attr_accessor :value

      # @param uuid [String]
      # @param characteristic [GATT::Characteristic]
      def initialize(uuid:, characteristic:)
        @uuid = uuid
        @characteristic = characteristic
        @value = nil
      end

      # @return [String] binary value
      def read_value
        ensure_adapter!
        ensure_connected!
        ensure_service_access!

        @value = adapter.read_descriptor(device.address, service_uuid, char_uuid, @uuid)
      end

      # @param data [String] binary data
      # @return [void]
      def write_value(data)
        ensure_adapter!
        ensure_connected!
        ensure_service_access!

        adapter.write_descriptor(device.address, service_uuid, char_uuid, @uuid, data)
        @value = data
      end

      private

      def device
        characteristic.service.device
      end

      def adapter
        device.send(:adapter)
      end

      def ensure_adapter!
        raise Errors::NotSupportedError, 'No adapter available' unless adapter
      end

      def ensure_connected!
        raise Errors::InvalidStateError, 'Device is not connected' unless device.connected?
      end

      def ensure_service_access!
        return if device.send(:allowed_service?, service_uuid)

        raise Errors::SecurityError, "Service not allowed by request_device options: #{service_uuid}"
      end

      def service_uuid
        characteristic.service.uuid
      end

      def char_uuid
        characteristic.uuid
      end
    end
  end
end
