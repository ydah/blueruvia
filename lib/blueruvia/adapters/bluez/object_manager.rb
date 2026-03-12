# frozen_string_literal: true

module BlueRuvia
  module Adapters
    class BlueZ
      class ObjectManager
        OBJECT_MANAGER_INTERFACE = 'org.freedesktop.DBus.ObjectManager'

        # @param dbus_connection [DBusConnection]
        def initialize(dbus_connection)
          @dbus_connection = dbus_connection
        end

        # @return [Hash] all managed objects
        def managed_objects
          root_proxy = @dbus_connection.proxy('/', OBJECT_MANAGER_INTERFACE)
          root_proxy.GetManagedObjects.first
        rescue ::DBus::Error => e
          raise Errors::NetworkError, "Failed to get managed objects: #{e.message}"
        end

        # @param interface_name [String]
        # @return [Hash] objects with the given interface
        def find_objects_by_interface(interface_name)
          managed_objects.select { |_, interfaces| interfaces.key?(interface_name) }
        end

        # @param adapter_path [String]
        # @param device_address [String]
        # @return [Hash]
        def find_device_objects(adapter_path, device_address)
          device_path = "#{adapter_path}/dev_#{device_address.tr(':', '_')}"
          managed_objects.select { |path, _| path.start_with?(device_path) }
        end
      end
    end
  end
end
