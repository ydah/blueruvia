# frozen_string_literal: true

module BlueRuvia
  module Adapters
    class Base
      # @param filters [Hash] scan filters
      # @param timeout [Integer] scan timeout in seconds
      # @return [Array<Hash>] discovered devices
      def start_scan(filters: {}, timeout: 10)
        raise NotImplementedError
      end

      # @return [void]
      def stop_scan
        raise NotImplementedError
      end

      # @param device_address [String]
      # @return [void]
      def connect(device_address)
        raise NotImplementedError
      end

      # @param device_address [String]
      # @return [void]
      def disconnect(device_address)
        raise NotImplementedError
      end

      # @param device_address [String]
      # @return [Array<Hash>] discovered services
      def discover_services(device_address)
        raise NotImplementedError
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @return [Array<Hash>] discovered characteristics
      def discover_characteristics(device_address, service_uuid)
        raise NotImplementedError
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @return [String] binary value
      def read_characteristic(device_address, service_uuid, char_uuid)
        raise NotImplementedError
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @param data [String] binary data
      # @param with_response [Boolean]
      # @return [void]
      def write_characteristic(device_address, service_uuid, char_uuid, data, with_response: true)
        raise NotImplementedError
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @param callback [Proc]
      # @return [void]
      def subscribe_characteristic(device_address, service_uuid, char_uuid, &)
        raise NotImplementedError
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @return [void]
      def unsubscribe_characteristic(device_address, service_uuid, char_uuid)
        raise NotImplementedError
      end
    end
  end
end
