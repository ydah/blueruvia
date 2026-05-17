# frozen_string_literal: true

require 'concurrent'
require_relative 'base'

module BlueRuvia
  module Adapters
    class BlueZ < Base # rubocop:disable Metrics/ClassLength
      require_relative 'bluez/dbus_connection'
      require_relative 'bluez/object_manager'
      require_relative 'bluez/signal_handler'

      OBJECT_MANAGER_INTERFACE = 'org.freedesktop.DBus.ObjectManager'
      PROPERTIES_INTERFACE = 'org.freedesktop.DBus.Properties'
      ADAPTER_INTERFACE = 'org.bluez.Adapter1'
      ADAPTER_PATH = '/org/bluez/hci0'
      DEVICE_INTERFACE = 'org.bluez.Device1'
      SERVICE_INTERFACE = 'org.bluez.GattService1'
      CHARACTERISTIC_INTERFACE = 'org.bluez.GattCharacteristic1'
      DESCRIPTOR_INTERFACE = 'org.bluez.GattDescriptor1'
      POLL_INTERVAL = 0.1
      DBUS_ERROR_CLASS_MAP = {
        /NotFound|DoesNotExist/ => Errors::NotFoundError,
        /NotPermitted|NotAuthorized|Authentication|PermissionDenied|AccessDenied/ => Errors::SecurityError,
        /NotSupported/ => Errors::NotSupportedError,
        /NotReady|InProgress|Already|InvalidArguments/ => Errors::InvalidStateError
      }.freeze
      DEVICE_INFO_PROPERTIES = {
        address: 'Address',
        name: 'Name',
        rssi: 'RSSI'
      }.freeze

      def initialize(
        dbus_connection: DBusConnection.new,
        object_manager: nil,
        signal_handler: nil,
        bluez_adapter: BlueRuvia.configuration.bluez_adapter,
        poll_interval: POLL_INTERVAL
      )
        super()
        @dbus_connection = dbus_connection
        @object_manager = object_manager || ObjectManager.new(@dbus_connection)
        @signal_handler = signal_handler || SignalHandler.new(@dbus_connection)
        @bluez_adapter = bluez_adapter
        @poll_interval = poll_interval
        @scanning = false
        @notification_subscriptions = {}
        @device_property_subscriptions = {}
        @disconnection_callbacks = Concurrent::Map.new
        @device_states = Concurrent::Map.new
      end

      # @return [Boolean]
      def scanning?
        @scanning
      end

      def start_scan(filters: [], timeout: 10, &)
        adapter_proxy = @dbus_connection.adapter_proxy(adapter_path)
        discovered = Concurrent::Array.new
        scan_subscriptions = subscribe_scan_signals(discovered, filters, &)
        apply_discovery_filter(adapter_proxy, filters)
        collect_cached_devices(discovered, filters, &)
        adapter_proxy.StartDiscovery
        @scanning = true
        process_scan_events(timeout)
        filter_devices(discovered, filters)
      rescue ::DBus::Error => e
        raise map_dbus_error(e, context: 'D-Bus error during scan', fallback: Errors::NetworkError)
      ensure
        Array(scan_subscriptions).each { |subscription_id| @signal_handler.unsubscribe(subscription_id) }
        stop_scan
      end

      def stop_scan
        return unless @scanning

        adapter_proxy = @dbus_connection.adapter_proxy(adapter_path)
        adapter_proxy.StopDiscovery
        @scanning = false
      rescue ::DBus::Error => e
        logger.debug("Failed to stop BlueZ discovery: #{e.message}")
        @scanning = false
      end

      def connect(device_address)
        subscribe_device_properties(device_address)
        device_proxy = device_proxy_for(device_address)
        device_proxy.Connect
        wait_for_services_resolved(device_address)
        update_device_state(device_address, connected: true)
      rescue ::DBus::Error => e
        raise map_dbus_error(e, context: 'Failed to connect', fallback: Errors::ConnectionError)
      end

      def disconnect(device_address)
        device_proxy = device_proxy_for(device_address)
        device_proxy.Disconnect
        wait_for_device_property(device_address, 'Connected', false)
        unsubscribe_device_properties(device_address)
        update_device_state(device_address, connected: false)
      rescue ::DBus::Error => e
        raise map_dbus_error(e, context: 'Failed to disconnect', fallback: Errors::NetworkError)
      end

      # @param device_address [String]
      # @param callback [Proc]
      # @return [void]
      def register_disconnection_callback(device_address, &callback)
        @disconnection_callbacks[device_address] = callback
      end

      # @param device_address [String]
      # @return [void]
      def unregister_disconnection_callback(device_address)
        @disconnection_callbacks.delete(device_address)
      end

      def discover_services(device_address)
        device_path = device_path_for(device_address)
        objects = @object_manager.find_objects_by_interface(SERVICE_INTERFACE)

        objects
          .select { |path, _| path.start_with?(device_path) }
          .map { |_, interfaces| build_service_hash(interfaces[SERVICE_INTERFACE]) }
      end

      def discover_characteristics(device_address, service_uuid)
        service_path = find_service_path(device_address, service_uuid)
        objects = @object_manager.find_objects_by_interface(CHARACTERISTIC_INTERFACE)

        objects
          .select { |path, _| path.start_with?(service_path) }
          .map { |_, interfaces| build_characteristic_hash(interfaces[CHARACTERISTIC_INTERFACE]) }
      end

      def discover_included_services(device_address, service_uuid)
        service_path = find_service_path(device_address, service_uuid)
        services = @object_manager.find_objects_by_interface(SERVICE_INTERFACE)
        service_props = services.dig(service_path, SERVICE_INTERFACE) || {}

        Array(service_props['Includes']).filter_map do |included_path|
          props = services.dig(included_path, SERVICE_INTERFACE)
          build_service_hash(props) if props
        end
      end

      def read_characteristic(device_address, service_uuid, char_uuid)
        char_proxy = find_characteristic_proxy(device_address, service_uuid, char_uuid)
        char_proxy.ReadValue({}).first.pack('C*')
      rescue ::DBus::Error => e
        raise map_dbus_error(e, context: 'Failed to read characteristic', fallback: Errors::NetworkError)
      end

      def write_characteristic(device_address, service_uuid, char_uuid, data, with_response: true)
        char_proxy = find_characteristic_proxy(device_address, service_uuid, char_uuid)
        type = with_response ? 'request' : 'command'
        char_proxy.WriteValue(data.unpack('C*'), { 'type' => type })
      rescue ::DBus::Error => e
        raise map_dbus_error(e, context: 'Failed to write characteristic', fallback: Errors::NetworkError)
      end

      def subscribe_characteristic(device_address, service_uuid, char_uuid, &callback)
        characteristic_path = find_characteristic_path(device_address, service_uuid, char_uuid)
        subscription_id =
          @signal_handler.subscribe(characteristic_path, PROPERTIES_INTERFACE, 'PropertiesChanged') do |args|
            handle_value_changed(args, &callback)
          end
        key = notification_key(device_address, service_uuid, char_uuid)
        @notification_subscriptions[key] = subscription_id
        char_proxy = @dbus_connection.proxy(characteristic_path, CHARACTERISTIC_INTERFACE)
        char_proxy.StartNotify
      rescue ::DBus::Error => e
        @notification_subscriptions.delete(key) if key
        @signal_handler.unsubscribe(subscription_id) if subscription_id
        raise map_dbus_error(e, context: 'Failed to subscribe', fallback: Errors::NetworkError)
      end

      def unsubscribe_characteristic(device_address, service_uuid, char_uuid)
        error = nil
        key = notification_key(device_address, service_uuid, char_uuid)
        char_proxy = find_characteristic_proxy(device_address, service_uuid, char_uuid)
        char_proxy.StopNotify
      rescue ::DBus::Error => e
        error = e
      ensure
        subscription_id = @notification_subscriptions.delete(key)
        @signal_handler.unsubscribe(subscription_id) if subscription_id
        raise map_dbus_error(error, context: 'Failed to unsubscribe', fallback: Errors::NetworkError) if error
      end

      def discover_descriptors(device_address, service_uuid, char_uuid)
        characteristic_path = find_characteristic_path(device_address, service_uuid, char_uuid)
        objects = @object_manager.find_objects_by_interface(DESCRIPTOR_INTERFACE)

        objects
          .select { |path, _| path.start_with?(characteristic_path) }
          .map { |_, interfaces| build_descriptor_hash(interfaces[DESCRIPTOR_INTERFACE]) }
      end

      def read_descriptor(device_address, service_uuid, char_uuid, descriptor_uuid)
        descriptor_proxy = find_descriptor_proxy(device_address, service_uuid, char_uuid, descriptor_uuid)
        descriptor_proxy.ReadValue({}).first.pack('C*')
      rescue ::DBus::Error => e
        raise map_dbus_error(e, context: 'Failed to read descriptor', fallback: Errors::NetworkError)
      end

      def write_descriptor(device_address, service_uuid, char_uuid, descriptor_uuid, data)
        descriptor_proxy = find_descriptor_proxy(device_address, service_uuid, char_uuid, descriptor_uuid)
        descriptor_proxy.WriteValue(data.unpack('C*'), {})
      rescue ::DBus::Error => e
        raise map_dbus_error(e, context: 'Failed to write descriptor', fallback: Errors::NetworkError)
      end

      def close
        stop_scan
        @signal_handler.close if @signal_handler.respond_to?(:close)
        @notification_subscriptions.clear
        @device_property_subscriptions.clear
        @disconnection_callbacks.clear
        @device_states.clear
      end

      private

      def logger
        BlueRuvia.configuration.logger
      end

      def map_dbus_error(error, context:, fallback:)
        error_class = mapped_dbus_error_class(error) || fallback
        error_class.new("#{context}: #{error.message}")
      end

      def mapped_dbus_error_class(error)
        error_text = dbus_error_text(error)
        DBUS_ERROR_CLASS_MAP.each do |pattern, error_class|
          return error_class if error_text.match?(pattern)
        end
        nil
      end

      def dbus_error_text(error)
        [
          error.class.name,
          (error.name if error.respond_to?(:name)),
          error.message
        ].compact.join(' ')
      end

      def adapter_path
        @adapter_path ||= resolve_adapter_path
      end

      def resolve_adapter_path
        return auto_adapter_path if @bluez_adapter.nil? || @bluez_adapter.to_s == 'auto'
        return @bluez_adapter if @bluez_adapter.to_s.start_with?('/org/bluez/')

        "/org/bluez/#{@bluez_adapter}"
      end

      def auto_adapter_path
        adapters = @object_manager.find_objects_by_interface(ADAPTER_INTERFACE)
        path, = adapters.find { |_, interfaces| interfaces.dig(ADAPTER_INTERFACE, 'Powered') }
        path ||= adapters.keys.first
        raise Errors::AdapterNotFoundError, 'No powered BlueZ adapter was found' unless path

        path
      end

      def apply_discovery_filter(adapter_proxy, filters)
        discovery_filter = { 'Transport' => 'le' }
        uuid_filter = filters.flat_map { |filter| filter.fetch(:services, []) }.map { |uuid| UUID.canonical(uuid) }.uniq
        discovery_filter['UUIDs'] = uuid_filter if uuid_filter.any?
        adapter_proxy.SetDiscoveryFilter(discovery_filter)
      end

      def subscribe_scan_signals(discovered, filters, &)
        [
          subscribe_device_discovery(discovered, &),
          subscribe_scan_property_updates(discovered, filters, &)
        ]
      end

      def subscribe_device_discovery(discovered)
        @signal_handler.subscribe('/', OBJECT_MANAGER_INTERFACE, 'InterfacesAdded') do |args|
          _, interfaces = args
          next unless interfaces.key?(DEVICE_INTERFACE)

          device_info = build_device_info(interfaces[DEVICE_INTERFACE])
          record_discovered_device(discovered, device_info)
          yield(device_info) if block_given?
        end
      end

      def subscribe_scan_property_updates(discovered, filters)
        @signal_handler.subscribe(
          adapter_path,
          PROPERTIES_INTERFACE,
          'PropertiesChanged',
          path_namespace: true
        ) do |args, object_path|
          handle_scan_properties_changed(discovered, filters, object_path, args) do |device_info|
            yield(device_info) if block_given?
          end
        end
      end

      def collect_cached_devices(discovered, filters)
        devices = @object_manager.find_objects_by_interface(DEVICE_INTERFACE)
        devices.each_value do |interfaces|
          device_info = build_device_info(interfaces[DEVICE_INTERFACE])
          next unless filters.empty? || RequestDeviceOptions.new(filters: filters).matches?(device_info)

          record_discovered_device(discovered, device_info)
          yield(device_info) if block_given?
        end
      end

      def record_discovered_device(discovered, device_info)
        existing_index = discovered.index { |existing| existing[:address] == device_info[:address] }
        if existing_index
          discovered[existing_index] = discovered[existing_index].merge(device_info.compact)
        else
          discovered << device_info
        end
        discovered[existing_index || -1]
      end

      def filter_devices(discovered, filters)
        return discovered.to_a if filters.empty?

        options = RequestDeviceOptions.new(filters: filters)
        discovered.select { |device| options.matches?(device) }.to_a
      end

      def device_path_for(address)
        "#{adapter_path}/dev_#{address.tr(':', '_')}"
      end

      def device_proxy_for(address)
        path = device_path_for(address)
        @dbus_connection.proxy(path, DEVICE_INTERFACE)
      end

      def subscribe_device_properties(device_address)
        device_path = device_path_for(device_address)
        subscription_id = @signal_handler.subscribe(device_path, PROPERTIES_INTERFACE, 'PropertiesChanged') do |args|
          handle_device_properties_changed(device_address, args)
        end
        @device_property_subscriptions[device_address] = subscription_id
      end

      def unsubscribe_device_properties(device_address)
        subscription_id = @device_property_subscriptions.delete(device_address)
        @signal_handler.unsubscribe(subscription_id) if subscription_id
      end

      def find_service_path(device_address, service_uuid)
        device_path = device_path_for(device_address)
        canonical_uuid = UUID.canonical(service_uuid)
        services = @object_manager.find_objects_by_interface(SERVICE_INTERFACE)

        service_path, = services.find do |path, interfaces|
          path.start_with?(device_path) && interfaces[SERVICE_INTERFACE]['UUID'] == canonical_uuid
        end

        raise Errors::NotFoundError, "Service not found: #{service_uuid}" unless service_path

        service_path
      end

      def find_characteristic_path(device_address, service_uuid, char_uuid)
        service_path = find_service_path(device_address, service_uuid)
        canonical_uuid = UUID.canonical(char_uuid)
        objects = @object_manager.find_objects_by_interface(CHARACTERISTIC_INTERFACE)

        path, = objects.find do |p, interfaces|
          p.start_with?(service_path) && interfaces[CHARACTERISTIC_INTERFACE]['UUID'] == canonical_uuid
        end

        raise Errors::NotFoundError, "Characteristic not found: #{char_uuid}" unless path

        path
      end

      def find_characteristic_proxy(device_address, service_uuid, char_uuid)
        path = find_characteristic_path(device_address, service_uuid, char_uuid)
        @dbus_connection.proxy(path, CHARACTERISTIC_INTERFACE)
      end

      def find_descriptor_proxy(device_address, service_uuid, char_uuid, descriptor_uuid)
        characteristic_path = find_characteristic_path(device_address, service_uuid, char_uuid)
        canonical_uuid = UUID.canonical(descriptor_uuid)
        objects = @object_manager.find_objects_by_interface(DESCRIPTOR_INTERFACE)

        path, = objects.find do |descriptor_path, interfaces|
          descriptor_path.start_with?(characteristic_path) &&
            interfaces[DESCRIPTOR_INTERFACE]['UUID'] == canonical_uuid
        end

        raise Errors::NotFoundError, "Descriptor not found: #{descriptor_uuid}" unless path

        @dbus_connection.proxy(path, DESCRIPTOR_INTERFACE)
      end

      def process_scan_events(timeout)
        stop_task = Concurrent::ScheduledTask.execute(timeout) { stop_scan }

        while @scanning
          @dbus_connection.process
          sleep(@poll_interval)
        end

        stop_task.cancel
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

      def build_descriptor_hash(props)
        { uuid: props['UUID'] }
      end

      def build_device_info(props, partial: false)
        info = {}
        DEVICE_INFO_PROPERTIES.each do |key, property_name|
          assign_device_info(info, key, props, property_name, partial)
        end
        assign_device_info(info, :services, props, 'UUIDs', partial) { |uuids| uuids || [] }
        assign_device_info(info, :manufacturer_data, props, 'ManufacturerData', partial) do |manufacturer_data|
          normalize_manufacturer_data(manufacturer_data)
        end
        info
      end

      def assign_device_info(info, key, props, property_name, partial)
        return if partial && !props.key?(property_name)

        info[key] = block_given? ? yield(props[property_name]) : props[property_name]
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

      def handle_device_properties_changed(device_address, args)
        _interface, changed, = args
        if changed.key?('ServicesResolved')
          update_device_state(device_address, services_resolved: changed['ServicesResolved'])
        end
        return unless changed.key?('Connected')

        connected = changed['Connected']
        previously_connected = update_device_state(device_address, connected: connected)
        return unless previously_connected && !connected

        @disconnection_callbacks[device_address]&.call
      end

      def handle_scan_properties_changed(discovered, filters, object_path, args)
        interface, changed, = args
        return unless interface == DEVICE_INTERFACE

        address = device_address_from_path(object_path)
        return unless address

        device_info = build_device_info(changed.merge('Address' => address), partial: true)
        updated_device = record_discovered_device(discovered, device_info)
        return if Array(filters).any? && !RequestDeviceOptions.new(filters: filters).matches?(updated_device)

        yield(updated_device) if block_given?
      end

      def device_address_from_path(object_path)
        device_segment = object_path&.split('/')&.find { |segment| segment.start_with?('dev_') }
        return unless device_segment

        device_segment.delete_prefix('dev_').tr('_', ':')
      end

      def update_device_state(device_address, **values)
        @device_states[device_address] ||= {}
        previous = @device_states[device_address][:connected]
        @device_states[device_address].merge!(values)
        previous
      end

      def wait_for_services_resolved(device_address)
        wait_for_device_property(device_address, 'ServicesResolved', true)
      rescue Errors::TimeoutError => e
        raise Errors::ConnectionError, e.message
      end

      def wait_for_device_property(device_address, property_name, expected_value)
        timeout = BlueRuvia.configuration.connection_timeout
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout

        until Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
          value = device_property(device_address, property_name)
          return if value == expected_value
          return if property_name == 'Connected' && expected_value == false && value.nil?

          @dbus_connection.process
          sleep(@poll_interval)
        end

        raise Errors::TimeoutError, "Timed out waiting for #{property_name} to become #{expected_value.inspect}"
      end

      def device_property(device_address, property_name)
        device_objects = @object_manager.find_device_objects(adapter_path, device_address)
        device_objects.dig(device_path_for(device_address), DEVICE_INTERFACE, property_name)
      end

      def normalize_manufacturer_data(manufacturer_data)
        return {} unless manufacturer_data

        manufacturer_data.to_h do |company_id, payload|
          [Integer(company_id), payload.pack('C*')]
        end
      end

      def notification_key(device_address, service_uuid, char_uuid)
        [device_address, UUID.canonical(service_uuid), UUID.canonical(char_uuid)].join('|')
      end
    end
  end
end
