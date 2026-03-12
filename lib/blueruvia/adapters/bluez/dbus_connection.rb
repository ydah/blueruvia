# frozen_string_literal: true

module BlueRuvia
  module Adapters
    class BlueZ
      class DBusConnection
        BLUEZ_SERVICE = 'org.bluez'

        def initialize
          @bus = nil
        end

        # @return [DBus::SystemBus]
        def bus
          @bus ||= begin
            require 'dbus'
            ::DBus::SystemBus.instance
          rescue LoadError
            raise Errors::AdapterNotFoundError,
                  'dbus gem is required for BlueZ adapter. Add it to your Gemfile.'
          rescue ::DBus::Error => e
            raise Errors::AdapterNotFoundError, "D-Bus is not available: #{e.message}"
          end
        end

        # @param path [String] D-Bus object path
        # @param interface [String] D-Bus interface name
        # @return [DBus::ProxyObjectInterface]
        def proxy(path, interface)
          obj = bus[BLUEZ_SERVICE][path]
          obj.introspect
          obj[interface]
        end

        # @param path [String] adapter path
        # @return [DBus::ProxyObjectInterface]
        def adapter_proxy(path)
          proxy(path, 'org.bluez.Adapter1')
        end
      end
    end
  end
end
