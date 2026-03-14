# frozen_string_literal: true

module BlueRuvia
  module GATT
    class Characteristic
      include Events::Emitter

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
      end

      # @return [String] binary value
      # @raise [Errors::NotSupportedError]
      def read_value
        raise Errors::NotSupportedError, 'No adapter available' unless adapter

        @value = adapter.read_characteristic(device.address, service.uuid, @uuid)
      end

      # @param data [String] binary data
      # @return [void]
      def write_value(data)
        raise Errors::NotSupportedError, 'No adapter available' unless adapter

        adapter.write_characteristic(device.address, service.uuid, @uuid, data, with_response: true)
      end

      # @param data [String] binary data
      # @return [void]
      def write_value_without_response(data)
        raise Errors::NotSupportedError, 'No adapter available' unless adapter

        adapter.write_characteristic(device.address, service.uuid, @uuid, data, with_response: false)
      end

      # @return [self]
      def start_notifications
        raise Errors::NotSupportedError, 'No adapter available' unless adapter

        adapter.subscribe_characteristic(device.address, service.uuid, @uuid) do |new_value|
          @value = new_value
          emit(:value_changed, new_value)
        end
        @notifying = true
        self
      end

      # @return [self]
      def stop_notifications
        raise Errors::NotSupportedError, 'No adapter available' unless adapter

        adapter.unsubscribe_characteristic(device.address, service.uuid, @uuid)
        @notifying = false
        self
      end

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
        raise Errors::NotSupportedError, 'No adapter available' unless adapter

        canonical = uuid ? UUID.canonical(uuid) : nil
        raw_descriptors = adapter.discover_descriptors(device.address, service.uuid, @uuid)

        raw_descriptors
          .select { |descriptor| canonical.nil? || descriptor[:uuid] == canonical }
          .map { |descriptor| Descriptor.new(uuid: descriptor[:uuid], characteristic: self) }
      end

      private

      def device
        service.device
      end

      def adapter
        device.send(:adapter)
      end
    end
  end
end
