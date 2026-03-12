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
      # @param name_or_short [String] a service/characteristic name or 16-bit hex string
      # @return [String] the canonical 128-bit UUID
      def canonical(name_or_short)
        short_code = ALL_UUIDS[name_or_short]
        if short_code
          format_uuid(short_code)
        elsif name_or_short.match?(/\A[0-9a-fA-F]{4}\z/)
          format_uuid(name_or_short.to_i(16))
        elsif name_or_short.match?(/\A[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\z/)
          name_or_short.downcase
        else
          raise Errors::NotFoundError, "Unknown UUID name or format: #{name_or_short}"
        end
      end

      # @param uuid [String] a 128-bit UUID string
      # @return [String, nil] the service/characteristic name, or nil
      def service_name(uuid)
        short = uuid[4..7].to_i(16)
        REVERSE_MAP[short]
      end

      private

      def format_uuid(short_code)
        format('%08x-0000-1000-8000-00805f9b34fb', short_code)
      end
    end
  end
end
