# frozen_string_literal: true

module BlueRuvia
  module Adapters
    class CoreBluetooth
      class DelegateProxy
        def initialize
          @listeners = {}
          @next_listener_id = 0
          @mutex = Mutex.new
        end

        def subscribe_scan(&)
          register_listener(:device_found, nil, &)
        end

        def subscribe_value_changed(device_address, service_uuid, char_uuid, &)
          register_listener(
            :characteristic_value_changed,
            notification_key(device_address, service_uuid, char_uuid),
            &
          )
        end

        def subscribe_device_disconnected(device_address, &)
          register_listener(:device_disconnected, device_address, &)
        end

        def unsubscribe(listener_id)
          @mutex.synchronize { @listeners.delete(listener_id) }
        end

        def dispatch(message)
          listeners_for(message).each { |listener| listener[:block].call(message.fetch('payload')) }
        end

        private

        def register_listener(event_name, key, &block)
          @mutex.synchronize do
            @next_listener_id += 1
            @listeners[@next_listener_id] = { event_name: event_name, key: key, block: block }
            @next_listener_id
          end
        end

        def listeners_for(message)
          event_name = message.fetch('name').to_sym
          key = listener_key(message)

          @mutex.synchronize do
            @listeners.values.select do |listener|
              listener[:event_name] == event_name && (listener[:key].nil? || listener[:key] == key)
            end
          end
        end

        def listener_key(message)
          event_name = message.fetch('name').to_sym
          payload = message.fetch('payload')
          return nil unless payload['device_address']

          case event_name
          when :characteristic_value_changed
            notification_key(
              payload.fetch('device_address'),
              payload.fetch('service_uuid'),
              payload.fetch('characteristic_uuid')
            )
          when :device_disconnected
            payload.fetch('device_address')
          end
        end

        def notification_key(device_address, service_uuid, char_uuid)
          [device_address, UUID.canonical(service_uuid), UUID.canonical(char_uuid)].join('|')
        end
      end
    end
  end
end
