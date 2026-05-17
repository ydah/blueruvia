# frozen_string_literal: true

require 'concurrent'
require 'securerandom'

module BlueRuvia
  module Adapters
    class BlueZ
      class SignalHandler
        def initialize(dbus_connection)
          @dbus_connection = dbus_connection
          @subscriptions = Concurrent::Map.new
          @registrations = Concurrent::Map.new
          @mutex = Mutex.new
          @thread_pool = Concurrent::CachedThreadPool.new
        end

        # @param object_path [String]
        # @param interface [String]
        # @param signal_name [String]
        # @param callback [Proc]
        # @return [String] subscription ID
        def subscribe(object_path, interface, signal_name, path_namespace: false, &callback)
          subscription_id = SecureRandom.uuid
          subscription = build_subscription(object_path, interface, signal_name, path_namespace, callback)

          @mutex.synchronize do
            @subscriptions[subscription_id] = subscription
            ensure_registration(subscription)
          end

          subscription_id
        end

        # @param subscription_id [String]
        # @return [void]
        def unsubscribe(subscription_id)
          @mutex.synchronize do
            subscription = @subscriptions.delete(subscription_id)
            unregister(subscription)
          end
        end

        # @return [void]
        def unsubscribe_all
          @subscriptions.each_key { |id| unsubscribe(id) }
        end

        # @return [void]
        def close
          unsubscribe_all
          @thread_pool.shutdown
        end

        # @param object_path [String]
        # @param interface [String]
        # @param signal_name [String]
        # @param args [Array]
        # @return [void]
        def dispatch(object_path, interface, signal_name, args)
          matching_subscriptions = @mutex.synchronize do
            @subscriptions.values.select do |subscription|
              matches_subscription?(subscription, object_path, interface, signal_name)
            end
          end

          matching_subscriptions.each do |subscription|
            @thread_pool.post { subscription[:callback].call(args, object_path) }
          end
        end

        private

        def build_subscription(object_path, interface, signal_name, path_namespace, callback)
          {
            object_path: object_path,
            interface: interface,
            signal_name: signal_name,
            path_namespace: path_namespace,
            callback: callback,
            key: subscription_key(object_path, interface, signal_name, path_namespace)
          }
        end

        def ensure_registration(subscription)
          registration = @registrations[subscription[:key]]
          if registration
            registration[:count] += 1
            return
          end

          rule = @dbus_connection.add_match_rule(
            path: subscription[:object_path],
            interface: subscription[:interface],
            signal_name: subscription[:signal_name],
            path_namespace: subscription[:path_namespace]
          ) do |args, object_path|
            dispatch(
              object_path || subscription[:object_path],
              subscription[:interface],
              subscription[:signal_name],
              args
            )
          end

          @registrations[subscription[:key]] = { count: 1, rule: rule }
        end

        def unregister(subscription)
          return unless subscription

          registration = @registrations[subscription[:key]]
          return unless registration

          registration[:count] -= 1
          return unless registration[:count] <= 0

          @dbus_connection.remove_match_rule(registration[:rule])
          @registrations.delete(subscription[:key])
        end

        def subscription_key(object_path, interface, signal_name, path_namespace)
          [object_path, interface, signal_name, path_namespace].join('|')
        end

        def matches_subscription?(subscription, object_path, interface, signal_name)
          matches_path?(subscription, object_path) &&
            subscription[:interface] == interface &&
            subscription[:signal_name] == signal_name
        end

        def matches_path?(subscription, object_path)
          return subscription[:object_path] == object_path unless subscription[:path_namespace]
          return true if subscription[:object_path] == '/'

          object_path == subscription[:object_path] ||
            object_path.start_with?("#{subscription[:object_path]}/")
        end
      end
    end
  end
end
