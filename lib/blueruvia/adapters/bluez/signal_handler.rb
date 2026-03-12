# frozen_string_literal: true

require 'concurrent'

module BlueRuvia
  module Adapters
    class BlueZ
      class SignalHandler
        def initialize(dbus_connection)
          @dbus_connection = dbus_connection
          @subscriptions = Concurrent::Map.new
          @thread_pool = Concurrent::CachedThreadPool.new
        end

        # @param object_path [String]
        # @param interface [String]
        # @param signal_name [String]
        # @param callback [Proc]
        # @return [String] subscription ID
        def subscribe(object_path, interface, signal_name, &callback)
          subscription_id = SecureRandom.uuid
          @subscriptions[subscription_id] = {
            object_path: object_path,
            interface: interface,
            signal_name: signal_name,
            callback: callback
          }
          subscription_id
        end

        # @param subscription_id [String]
        # @return [void]
        def unsubscribe(subscription_id)
          @subscriptions.delete(subscription_id)
        end

        # @return [void]
        def unsubscribe_all
          @subscriptions.each_key { |id| unsubscribe(id) }
        end

        # @param object_path [String]
        # @param interface [String]
        # @param signal_name [String]
        # @param args [Array]
        # @return [void]
        def dispatch(object_path, interface, signal_name, args)
          @subscriptions.each_value do |sub|
            next unless matches_subscription?(sub, object_path, interface, signal_name)

            @thread_pool.post { sub[:callback].call(args) }
          end
        end

        private

        def matches_subscription?(sub, object_path, interface, signal_name)
          sub[:object_path] == object_path &&
            sub[:interface] == interface &&
            sub[:signal_name] == signal_name
        end
      end
    end
  end
end
