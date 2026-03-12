# frozen_string_literal: true

require 'concurrent'
require_relative 'base'
require_relative 'bluez/dbus_connection'
require_relative 'bluez/object_manager'
require_relative 'bluez/signal_handler'

module BlueRuvia
  module Adapters
    class BlueZ < Base # rubocop:disable Metrics/ClassLength
      ADAPTER_PATH = '/org/bluez/hci0'
      DEVICE_INTERFACE = 'org.bluez.Device1'
      SERVICE_INTERFACE = 'org.bluez.GattService1'
      CHARACTERISTIC_INTERFACE = 'org.bluez.GattCharacteristic1'

      def initialize
        super
        @dbus_connection = DBusConnection.new
        @object_manager = ObjectManager.new(@dbus_connection)
        @signal_handler = SignalHandler.new(@dbus_connection)
        @scanning = false
      end

      # @return [Boolean]
      def scanning?
        @scanning
      end

      def start_scan(filters: {}, timeout: 10)
        adapter_proxy = @dbus_connection.adapter_proxy(ADAPTER_PATH)
        apply_discovery_filter(adapter_proxy)
        adapter_proxy.StartDiscovery
        @scanning = true

        discovered = Concurrent::Array.new
        subscribe_device_discovery(discovered)

        sleep(timeout)
        stop_scan
        filter_devices(discovered, filters)
      rescue ::DBus::Error => e
        raise Errors::NetworkError, "D-Bus error during scan: #{e.message}"
      end

      def stop_scan
        return unless @scanning

        adapter_proxy = @dbus_connection.adapter_proxy(ADAPTER_PATH)
        adapter_proxy.StopDiscovery
        @scanning = false
      rescue ::DBus::Error
        @scanning = false
      end

      def connect(device_address)
        device_proxy = device_proxy_for(device_address)
        device_proxy.Connect
      rescue ::DBus::Error => e
        raise Errors::ConnectionError, "Failed to connect: #{e.message}"
      end

      def disconnect(device_address)
        device_proxy = device_proxy_for(device_address)
        device_proxy.Disconnect
      rescue ::DBus::Error => e
        raise Errors::NetworkError, "Failed to disconnect: #{e.message}"
      end

      def discover_services(device_address)
        device_path = device_path_for(device_address)
        objects = @object_manager.find_objects_by_interface(SERVICE_INTERFACE)

        objects
          .select { |path, _| path.start_with?(device_path) }
          .map { |_, interfaces| build_service_hash(interfaces[SERVICE_INTERFACE]) }
      end

      def discover_characteristics(device_address, _service_uuid)
        device_path = device_path_for(device_address)
        objects = @object_manager.find_objects_by_interface(CHARACTERISTIC_INTERFACE)

        objects
          .select { |path, _| path.start_with?(device_path) }
          .map { |_, interfaces| build_characteristic_hash(interfaces[CHARACTERISTIC_INTERFACE]) }
      end

      def read_characteristic(device_address, service_uuid, char_uuid)
        char_proxy = find_characteristic_proxy(device_address, service_uuid, char_uuid)
        char_proxy.ReadValue({}).first.pack('C*')
      rescue ::DBus::Error => e
        raise Errors::NetworkError, "Failed to read characteristic: #{e.message}"
      end

      def write_characteristic(device_address, service_uuid, char_uuid, data, with_response: true)
        char_proxy = find_characteristic_proxy(device_address, service_uuid, char_uuid)
        type = with_response ? 'request' : 'command'
        char_proxy.WriteValue(data.unpack('C*'), { 'type' => type })
      rescue ::DBus::Error => e
        raise Errors::NetworkError, "Failed to write characteristic: #{e.message}"
      end

      def subscribe_characteristic(device_address, service_uuid, char_uuid, &callback)
        char_proxy = find_characteristic_proxy(device_address, service_uuid, char_uuid)
        @signal_handler.subscribe(char_proxy.path, 'org.freedesktop.DBus.Properties', 'PropertiesChanged') do |args|
          handle_value_changed(args, &callback)
        end
        char_proxy.StartNotify
      rescue ::DBus::Error => e
        raise Errors::NetworkError, "Failed to subscribe: #{e.message}"
      end

      def unsubscribe_characteristic(device_address, service_uuid, char_uuid)
        char_proxy = find_characteristic_proxy(device_address, service_uuid, char_uuid)
        char_proxy.StopNotify
      rescue ::DBus::Error => e
        raise Errors::NetworkError, "Failed to unsubscribe: #{e.message}"
      end

      private

      def apply_discovery_filter(adapter_proxy)
        adapter_proxy.SetDiscoveryFilter({ 'Transport' => 'le' })
      end

      def subscribe_device_discovery(discovered)
        @signal_handler.subscribe('/', 'org.freedesktop.DBus.ObjectManager', 'InterfacesAdded') do |args|
          _, interfaces = args
          next unless interfaces.key?(DEVICE_INTERFACE)

          props = interfaces[DEVICE_INTERFACE]
          discovered << {
            address: props['Address'],
            name: props['Name'],
            rssi: props['RSSI'],
            services: props['UUIDs'] || []
          }
        end
      end

      def filter_devices(discovered, filters)
        return discovered.to_a if filters.empty?

        discovered.select { |device| scan_filter_match?(device, filters) }
      end

      def scan_filter_match?(device, filters)
        return true if filters.empty?
        return true unless filters[:services]

        required = filters[:services].map { |s| UUID.canonical(s) }
        (required - (device[:services] || [])).empty?
      end

      def device_path_for(address)
        "#{ADAPTER_PATH}/dev_#{address.tr(':', '_')}"
      end

      def device_proxy_for(address)
        path = device_path_for(address)
        @dbus_connection.proxy(path, DEVICE_INTERFACE)
      end

      def find_characteristic_proxy(device_address, _service_uuid, char_uuid)
        device_path = device_path_for(device_address)
        objects = @object_manager.find_objects_by_interface(CHARACTERISTIC_INTERFACE)

        path, = objects.find do |p, interfaces|
          p.start_with?(device_path) && interfaces[CHARACTERISTIC_INTERFACE]['UUID'] == char_uuid
        end

        raise Errors::NotFoundError, "Characteristic not found: #{char_uuid}" unless path

        @dbus_connection.proxy(path, CHARACTERISTIC_INTERFACE)
      end

      def build_service_hash(props)
        { uuid: props['UUID'], primary: props['Primary'] }
      end

      def build_characteristic_hash(props)
        {
          uuid: props['UUID'],
          properties: parse_characteristic_flags(props['Flags'] || [])
        }
      end

      def parse_characteristic_flags(flags)
        {
          broadcast: flags.include?('broadcast'),
          read: flags.include?('read'),
          write_without_response: flags.include?('write-without-response'),
          write: flags.include?('write'),
          notify: flags.include?('notify'),
          indicate: flags.include?('indicate'),
          authenticated_signed_writes: flags.include?('authenticated-signed-writes'),
          extended_properties: flags.include?('extended-properties')
        }
      end

      def handle_value_changed(args, &callback)
        _interface, changed, = args
        return unless changed.key?('Value')

        value = changed['Value'].pack('C*')
        callback.call(value)
      end
    end
  end
end
