# frozen_string_literal: true

require_relative 'base'

module BlueRuvia
  module Adapters
    class CoreBluetooth < Base # rubocop:disable Metrics/ClassLength
      require_relative 'core_bluetooth/helper_runtime'
      require_relative 'core_bluetooth/ffi_bindings'
      require_relative 'core_bluetooth/delegate_proxy'
      require_relative 'core_bluetooth/process_client'

      SCAN_TIMEOUT_BUFFER = 5
      ERROR_CLASS_MAP = {
        'adapter_not_found' => Errors::AdapterNotFoundError,
        'connection' => Errors::ConnectionError,
        'invalid_state' => Errors::InvalidStateError,
        'network' => Errors::NetworkError,
        'not_found' => Errors::NotFoundError,
        'security' => Errors::SecurityError,
        'timeout' => Errors::TimeoutError,
        'unsupported' => Errors::NotSupportedError
      }.freeze

      def initialize(client: nil, delegate_proxy: DelegateProxy.new)
        super()
        @client = client
        @delegate_proxy = delegate_proxy
        @notification_listeners = {}
        @disconnection_listeners = {}
      end

      # @param filters [Array<Hash>]
      # @param timeout [Integer]
      # @yieldparam device_info [Hash]
      # @return [Array<Hash>]
      def start_scan(filters: [], timeout: 10, &block)
        listener_id = @delegate_proxy.subscribe_scan { |payload| block&.call(normalize_device(payload)) }
        response = client.request(
          'start_scan',
          { 'service_uuids' => extract_scan_service_uuids(filters), 'timeout' => timeout },
          timeout: timeout + SCAN_TIMEOUT_BUFFER
        )
        Array(response).map { |payload| normalize_device(payload) }
      rescue ProcessClient::CommandError => e
        raise map_command_error(e)
      ensure
        @delegate_proxy.unsubscribe(listener_id) if listener_id
      end

      # @return [void]
      def stop_scan
        return unless @client

        client.request('stop_scan', {}, timeout: timeout_for_operations)
      rescue ProcessClient::CommandError => e
        raise map_command_error(e)
      end

      # @param device_address [String]
      # @return [void]
      def connect(device_address)
        client.request('connect', { 'device_address' => device_address }, timeout: connection_timeout)
      rescue ProcessClient::CommandError => e
        raise map_command_error(e)
      end

      # @param device_address [String]
      # @return [void]
      def disconnect(device_address)
        client.request('disconnect', { 'device_address' => device_address }, timeout: connection_timeout)
      rescue ProcessClient::CommandError => e
        raise map_command_error(e)
      end

      # @param device_address [String]
      # @param callback [Proc]
      # @return [void]
      def register_disconnection_callback(device_address, &)
        unregister_disconnection_callback(device_address)
        @disconnection_listeners[device_address] =
          @delegate_proxy.subscribe_device_disconnected(device_address, &)
      end

      # @param device_address [String]
      # @return [void]
      def unregister_disconnection_callback(device_address)
        listener_id = @disconnection_listeners.delete(device_address)
        @delegate_proxy.unsubscribe(listener_id) if listener_id
      end

      # @param device_address [String]
      # @return [Array<Hash>]
      def discover_services(device_address)
        response = client.request(
          'discover_services',
          { 'device_address' => device_address },
          timeout: timeout_for_operations
        )
        Array(response).map { |service| normalize_service(service) }
      rescue ProcessClient::CommandError => e
        raise map_command_error(e)
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @return [Array<Hash>]
      def discover_characteristics(device_address, service_uuid)
        response = client.request(
          'discover_characteristics',
          { 'device_address' => device_address, 'service_uuid' => UUID.canonical(service_uuid) },
          timeout: timeout_for_operations
        )
        Array(response).map { |characteristic| normalize_characteristic(characteristic) }
      rescue ProcessClient::CommandError => e
        raise map_command_error(e)
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @return [Array<Hash>]
      def discover_included_services(device_address, service_uuid)
        response = client.request(
          'discover_included_services',
          { 'device_address' => device_address, 'service_uuid' => UUID.canonical(service_uuid) },
          timeout: timeout_for_operations
        )
        Array(response).map { |service| normalize_service(service) }
      rescue ProcessClient::CommandError => e
        raise map_command_error(e)
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @return [String]
      def read_characteristic(device_address, service_uuid, char_uuid)
        response = client.request(
          'read_characteristic',
          characteristic_params(device_address, service_uuid, char_uuid),
          timeout: timeout_for_operations
        )
        decode_value(response)
      rescue ProcessClient::CommandError => e
        raise map_command_error(e)
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @param data [String]
      # @param with_response [Boolean]
      # @return [void]
      def write_characteristic(device_address, service_uuid, char_uuid, data, with_response: true)
        params = characteristic_params(device_address, service_uuid, char_uuid).merge(
          'data' => encode_data(data),
          'with_response' => with_response
        )

        client.request(
          'write_characteristic',
          params,
          timeout: timeout_for_operations
        )
      rescue ProcessClient::CommandError => e
        raise map_command_error(e)
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @return [void]
      def subscribe_characteristic(device_address, service_uuid, char_uuid, &callback)
        key = notification_key(device_address, service_uuid, char_uuid)
        listener_id = @delegate_proxy.subscribe_value_changed(device_address, service_uuid, char_uuid) do |payload|
          callback&.call(decode_data(payload.fetch('value')))
        end
        @notification_listeners[key] = listener_id
        client.request(
          'subscribe_characteristic',
          characteristic_params(device_address, service_uuid, char_uuid),
          timeout: timeout_for_operations
        )
      rescue ProcessClient::CommandError => e
        @notification_listeners.delete(key) if key
        @delegate_proxy.unsubscribe(listener_id) if listener_id
        raise map_command_error(e)
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @return [void]
      def unsubscribe_characteristic(device_address, service_uuid, char_uuid)
        key = notification_key(device_address, service_uuid, char_uuid)
        client.request(
          'unsubscribe_characteristic',
          characteristic_params(device_address, service_uuid, char_uuid),
          timeout: timeout_for_operations
        )
      rescue ProcessClient::CommandError => e
        raise map_command_error(e)
      ensure
        listener_id = @notification_listeners.delete(key)
        @delegate_proxy.unsubscribe(listener_id) if listener_id
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @return [Array<Hash>]
      def discover_descriptors(device_address, service_uuid, char_uuid)
        response = client.request(
          'discover_descriptors',
          characteristic_params(device_address, service_uuid, char_uuid),
          timeout: timeout_for_operations
        )
        Array(response).map { |descriptor| normalize_descriptor(descriptor) }
      rescue ProcessClient::CommandError => e
        raise map_command_error(e)
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @param descriptor_uuid [String]
      # @return [String]
      def read_descriptor(device_address, service_uuid, char_uuid, descriptor_uuid)
        response = client.request(
          'read_descriptor',
          descriptor_params(device_address, service_uuid, char_uuid, descriptor_uuid),
          timeout: timeout_for_operations
        )
        decode_value(response)
      rescue ProcessClient::CommandError => e
        raise map_command_error(e)
      end

      # @param device_address [String]
      # @param service_uuid [String]
      # @param char_uuid [String]
      # @param descriptor_uuid [String]
      # @param data [String]
      # @return [void]
      def write_descriptor(device_address, service_uuid, char_uuid, descriptor_uuid, data)
        client.request(
          'write_descriptor',
          descriptor_params(device_address, service_uuid, char_uuid, descriptor_uuid).merge(
            'data' => encode_data(data)
          ),
          timeout: timeout_for_operations
        )
      rescue ProcessClient::CommandError => e
        raise map_command_error(e)
      end

      # @return [void]
      def close
        @notification_listeners.each_value { |listener_id| @delegate_proxy.unsubscribe(listener_id) }
        @disconnection_listeners.each_value { |listener_id| @delegate_proxy.unsubscribe(listener_id) }
        @notification_listeners.clear
        @disconnection_listeners.clear
        @client&.close
        @client = nil
      end

      private

      def client
        @client ||= ProcessClient.new(delegate_proxy: @delegate_proxy)
      end

      def extract_scan_service_uuids(filters)
        Array(filters)
          .flat_map { |filter| Array(filter[:services] || filter['services']) }
          .map { |uuid| UUID.canonical(uuid) }
          .uniq
      end

      def characteristic_params(device_address, service_uuid, char_uuid)
        {
          'device_address' => device_address,
          'service_uuid' => UUID.canonical(service_uuid),
          'characteristic_uuid' => UUID.canonical(char_uuid)
        }
      end

      def descriptor_params(device_address, service_uuid, char_uuid, descriptor_uuid)
        characteristic_params(device_address, service_uuid, char_uuid).merge(
          'descriptor_uuid' => UUID.canonical(descriptor_uuid)
        )
      end

      def normalize_device(payload)
        {
          address: payload.fetch('address'),
          name: payload['name'],
          rssi: payload['rssi'],
          services: Array(payload['services']).map { |uuid| UUID.canonical(uuid) },
          manufacturer_data: decode_manufacturer_data(payload['manufacturer_data'])
        }
      end

      def normalize_service(payload)
        {
          uuid: UUID.canonical(payload.fetch('uuid')),
          primary: payload.fetch('primary', true)
        }
      end

      def normalize_characteristic(payload)
        {
          uuid: UUID.canonical(payload.fetch('uuid')),
          properties: symbolize_properties(payload.fetch('properties', {}))
        }
      end

      def normalize_descriptor(payload)
        { uuid: UUID.canonical(payload.fetch('uuid')) }
      end

      def decode_manufacturer_data(payload)
        return {} unless payload

        payload.each_with_object({}) do |(company_id, encoded_data), decoded|
          decoded[Integer(company_id)] = decode_data(encoded_data)
        end
      end

      def symbolize_properties(payload)
        payload.each_with_object({}) do |(name, value), flags|
          flags[name.to_sym] = value
        end
      end

      def decode_value(payload)
        decode_data(payload.fetch('value'))
      end

      def encode_data(data)
        [data].pack('m0')
      end

      def decode_data(data)
        data.unpack1('m0')
      end

      def notification_key(device_address, service_uuid, char_uuid)
        [device_address, UUID.canonical(service_uuid), UUID.canonical(char_uuid)].join('|')
      end

      def connection_timeout
        BlueRuvia.configuration.connection_timeout
      end

      def timeout_for_operations
        connection_timeout
      end

      def map_command_error(error)
        (ERROR_CLASS_MAP[error.code] || Errors::BlueRuviaError).new(error.message)
      end
    end
  end
end
