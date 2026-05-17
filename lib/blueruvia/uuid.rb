# frozen_string_literal: true

module BlueRuvia
  module UUID
    BASE_UUID = '00000000-0000-1000-8000-00805f9b34fb'

    SERVICES = {
      'generic_access' => 0x1800,
      'generic_attribute' => 0x1801,
      'heart_rate' => 0x180D,
      'battery_service' => 0x180F,
      'device_information' => 0x180A,
      'blood_pressure' => 0x1810,
      'health_thermometer' => 0x1809,
      'tx_power' => 0x1804,
      'current_time' => 0x1805,
      'environmental_sensing' => 0x181A
    }.freeze

    CHARACTERISTICS = {
      'heart_rate_measurement' => 0x2A37,
      'battery_level' => 0x2A19,
      'device_name' => 0x2A00,
      'appearance' => 0x2A01,
      'manufacturer_name_string' => 0x2A29,
      'model_number_string' => 0x2A24,
      'serial_number_string' => 0x2A25,
      'temperature_measurement' => 0x2A1C
    }.freeze

    ALL_UUIDS = SERVICES.merge(CHARACTERISTICS).freeze
    REVERSE_MAP = ALL_UUIDS.invert.freeze

    class << self
      # @param name_or_short [String, Symbol, Integer] a service/characteristic name or assigned number
      # @return [String] the canonical 128-bit UUID
      def canonical(name_or_short)
        return format_uuid(name_or_short) if name_or_short.is_a?(Integer)

        value = name_or_short.to_s
        short_code = ALL_UUIDS[value]
        return format_uuid(short_code) if short_code
        return format_uuid(assigned_number(value)) if assigned_number?(value)
        return value.downcase if full_uuid?(value)

        raise Errors::NotFoundError, "Unknown UUID name or format: #{name_or_short}"
      end

      # @param uuid [String] a 128-bit UUID string
      # @return [String, nil] the service/characteristic name, or nil
      def service_name(uuid)
        short = canonical(uuid)[4..7].to_i(16)
        REVERSE_MAP[short]
      end

      alias name service_name
      alias assigned_name service_name

      private

      def assigned_number?(value)
        value.match?(/\A0x[0-9a-fA-F]{1,8}\z/) ||
          value.match?(/\A[0-9a-fA-F]{4}\z/) ||
          value.match?(/\A[0-9a-fA-F]{8}\z/)
      end

      def assigned_number(value)
        value.delete_prefix('0x').to_i(16)
      end

      def full_uuid?(value)
        value.match?(/\A[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\z/)
      end

      def format_uuid(short_code)
        unless short_code.between?(0, 0xffffffff)
          raise Errors::NotFoundError, "Unknown UUID assigned number: #{short_code}"
        end

        format('%08x-0000-1000-8000-00805f9b34fb', short_code)
      end
    end
  end
end
