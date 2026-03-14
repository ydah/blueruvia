# frozen_string_literal: true

module BlueRuvia
  module Adapters
    class Base
      # @param filters [Array<Hash>] scan filters
      # @param timeout [Integer] scan timeout in seconds
      # @yieldparam device_info [Hash] discovered device information
      # @return [Array<Hash>] discovered devices
      def start_scan(filters: [], timeout: 10)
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
      # @param callback [Proc]
      # @return [void]
      def register_disconnection_callback(device_address, &)
        raise NotImplementedError
      end

      # @param device_address [String]
      # @return [void]
      def unregister_disconnection_callback(device_address)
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
      # @return [Array<Hash>] included services
      def discover_included_services(device_address, service_uuid)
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

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @return [Array<Hash>] descriptors
      def discover_descriptors(device_address, service_uuid, char_uuid)
        raise NotImplementedError
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @param descriptor_uuid [String]
      # @return [String] binary value
      def read_descriptor(device_address, service_uuid, char_uuid, descriptor_uuid)
        raise NotImplementedError
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @param descriptor_uuid [String]
      # @param data [String]
      # @return [void]
      def write_descriptor(device_address, service_uuid, char_uuid, descriptor_uuid, data)
        raise NotImplementedError
      end
    end
  end
end
