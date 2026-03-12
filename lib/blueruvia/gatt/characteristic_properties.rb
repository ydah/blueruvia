# frozen_string_literal: true

module BlueRuvia
  module GATT
    class CharacteristicProperties
      PROPERTY_FLAGS = %i[
        broadcast
        read
        write_without_response
        write
        notify
        indicate
        authenticated_signed_writes
        extended_properties
      ].freeze

      # @param flags [Hash{Symbol => Boolean}]
      def initialize(**flags)
        PROPERTY_FLAGS.each do |flag|
          instance_variable_set(:"@#{flag}", !!flags[flag])
        end
      end

      PROPERTY_FLAGS.each do |flag|
        define_method(:"#{flag}?") do
          instance_variable_get(:"@#{flag}")
        end
      end

      # @return [Array<Symbol>]
      def to_a
        PROPERTY_FLAGS.select { |flag| send(:"#{flag}?") }
      end
    end
  end
end
