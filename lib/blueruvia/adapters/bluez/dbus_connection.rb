# frozen_string_literal: true

module BlueRuvia
  module Adapters
    class BlueZ
      class DBusConnection
        BLUEZ_SERVICE = 'org.bluez'
        SIGNAL_RULE_TEMPLATE =
          "type='signal',sender='#{BLUEZ_SERVICE}',interface='%<interface>s'," \
          "member='%<signal_name>s',%<path_match>s='%<path>s'".freeze

        def initialize
          @bus = nil
        end

        # @return [DBus::SystemBus]
        def bus
          @bus ||= begin
            Kernel.require('dbus')
            ::DBus::SystemBus.instance
          rescue LoadError
            raise Errors::AdapterNotFoundError,
                  "ruby-dbus gem is required for BlueZ adapter. Add gem 'ruby-dbus', require: 'dbus' to your Gemfile."
          rescue ::DBus::Error => e
            raise Errors::AdapterNotFoundError, "D-Bus is not available: #{e.message}"
          end
        end

        # @param path [String] D-Bus object path
        # @param interface [String] D-Bus interface name
        # @return [DBus::ProxyObjectInterface]
        def proxy(path, interface)
          proxy_object(path)[interface]
        end

        # @param path [String] adapter path
        # @return [DBus::ProxyObjectInterface]
        def adapter_proxy(path)
          proxy(path, 'org.bluez.Adapter1')
        end

        # @param path [String]
        # @return [DBus::ProxyObject]
        def proxy_object(path)
          object = bus[BLUEZ_SERVICE][path]
          object.introspect
          object
        end

        # @param path [String]
        # @param interface [String]
        # @param signal_name [String]
        # @param callback [Proc]
        # @param path_namespace [Boolean] match the path and its descendants
        # @return [String] the registered match rule
        def add_match_rule(path:, interface:, signal_name:, path_namespace: false, &callback)
          rule = format(
            SIGNAL_RULE_TEMPLATE,
            path: path,
            path_match: path_namespace ? 'path_namespace' : 'path',
            interface: interface,
            signal_name: signal_name
          )
          bus.add_match(rule) do |message|
            callback.call(extract_message_args(message), extract_message_path(message))
          end
          rule
        end

        # @param rule [String]
        # @return [void]
        def remove_match_rule(rule)
          bus.remove_match(rule) if bus.respond_to?(:remove_match)
        end

        # @return [void]
        def process
          bus.process if bus.respond_to?(:process)
        end

        private

        def extract_message_args(message)
          return message.params if message.respond_to?(:params)

          Array(message)
        end

        def extract_message_path(message)
          return message.path if message.respond_to?(:path)
          return message.object_path if message.respond_to?(:object_path)

          nil
        end
      end
    end
  end
end
