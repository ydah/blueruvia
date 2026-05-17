# frozen_string_literal: true

module BlueRuvia
  module GATT
    class Characteristic
      include Events::Emitter

      ACCESS_ERROR = 'Service not allowed'

      attr_reader :uuid, :service, :properties
      attr_accessor :value

      # @param uuid [String]
      # @param service [GATT::Service]
      # @param properties [CharacteristicProperties]
      def initialize(uuid:, service:, properties: CharacteristicProperties.new)
        @uuid = uuid
        @service = service
        @properties = properties
        @value = nil
        @notifying = false
        reset_notifying_on_disconnect
      end

      # @return [String] binary value
      # @raise [Errors::NotSupportedError]
      def read_value
        ensure_adapter!
        ensure_connected!
        ensure_service_access!
        ensure_readable!

        @value = adapter.read_characteristic(device.address, service.uuid, @uuid)
      end

      # @param data [String] binary data
      # @return [void]
      def write_value(data)
        ensure_adapter!
        ensure_connected!
        ensure_service_access!
        ensure_writable!

        adapter.write_characteristic(device.address, service.uuid, @uuid, data, with_response: true)
        @value = data
      end

      alias write_value_with_response write_value

      # @param data [String] binary data
      # @return [void]
      def write_value_without_response(data)
        ensure_adapter!
        ensure_connected!
        ensure_service_access!
        ensure_writable_without_response!

        adapter.write_characteristic(device.address, service.uuid, @uuid, data, with_response: false)
        @value = data
      end

      # @return [self]
      def start_notifications
        ensure_adapter!
        ensure_connected!
        ensure_service_access!
        ensure_notifiable!
        return self if notifying?

        adapter.subscribe_characteristic(device.address, service.uuid, @uuid) do |new_value|
          @value = new_value
          emit(:value_changed, new_value)
        end
        @notifying = true
        self
      end

      # @return [self]
      def stop_notifications
        ensure_adapter!
        ensure_connected!
        ensure_service_access!
        ensure_notifiable!
        return self unless notifying?

        adapter.unsubscribe_characteristic(device.address, service.uuid, @uuid)
        @notifying = false
        self
      end

      def on_value_changed(&) = on(:value_changed, &)

      # @return [Boolean]
      def notifying?
        @notifying
      end

      # @param uuid [String]
      # @return [GATT::Descriptor]
      # @raise [Errors::NotFoundError]
      def get_descriptor(uuid)
        descriptors = get_descriptors(uuid)
        raise Errors::NotFoundError, "Descriptor not found: #{uuid}" if descriptors.empty?

        descriptors.first
      end

      # @param uuid [String, nil]
      # @return [Array<GATT::Descriptor>]
      def get_descriptors(uuid = nil)
        ensure_adapter!
        ensure_connected!
        ensure_service_access!

        matching_descriptors(uuid)
          .map { |descriptor| Descriptor.new(uuid: descriptor[:uuid], characteristic: self) }
      end

      private

      def device = service.device

      def adapter = device.send(:adapter)

      def ensure_adapter! = adapter || raise(Errors::NotSupportedError, 'No adapter available')

      def ensure_connected! = device.connected? || raise(Errors::InvalidStateError, 'Device is not connected')

      def ensure_service_access! = allowed_service? || raise(Errors::SecurityError, "#{ACCESS_ERROR}: #{service.uuid}")

      def allowed_service? = device.send(:allowed_service?, service.uuid)

      def ensure_readable! = properties.read? || unsupported!('read')

      def ensure_writable! = properties.write? || unsupported!('write')

      def ensure_writable_without_response!
        properties.write_without_response? || unsupported!('write without response')
      end

      def ensure_notifiable! = (properties.notify? || properties.indicate?) || unsupported!('notifications')

      def matching_descriptors(uuid)
        canonical = uuid ? UUID.canonical(uuid) : nil
        adapter.discover_descriptors(device.address, service.uuid, @uuid)
               .select { |descriptor| canonical.nil? || descriptor[:uuid] == canonical }
      end

      def unsupported!(operation)
        raise Errors::NotSupportedError, "Characteristic #{@uuid} does not support #{operation}"
      end

      def reset_notifying_on_disconnect
        device.on(:gatt_server_disconnected) { @notifying = false }
      end
    end
  end
end
