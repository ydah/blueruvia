# frozen_string_literal: true

module BlueRuvia
  class ManufacturerDataMatcher
    ENTRY_KEYS = %i[company_identifier id].freeze
    VALUE_KEYS = %i[data data_prefix value].freeze

    class << self
      def normalize(manufacturer_data)
        return nil if manufacturer_data.nil?

        normalized_source(manufacturer_data).transform_values { |value| value&.b }
      end

      def matches?(expected_data, actual_data)
        return true unless expected_data

        normalized_actual_data = normalize(actual_data || {})
        expected_data.all? do |company_id, expected_value|
          actual_value = normalized_actual_data[company_id]
          next false if actual_value.nil?

          expected_value.nil? || actual_value.start_with?(expected_value)
        end
      end

      private

      def normalized_source(manufacturer_data)
        return normalize_entries(manufacturer_data) if manufacturer_data.is_a?(Array)
        return normalize_single_entry(manufacturer_data) if single_entry?(manufacturer_data)
        return normalize_mapping(manufacturer_data) if manufacturer_data.is_a?(Hash)

        raise Errors::BlueRuviaError, 'manufacturer_data must be a Hash or Array'
      end

      def normalize_entries(entries)
        entries.to_h { |entry| normalize_entry(entry) }
      end

      def normalize_single_entry(entry)
        company_id, value = normalize_entry(entry)
        { company_id => value }
      end

      def normalize_mapping(manufacturer_data)
        manufacturer_data.to_h do |company_id, value|
          [normalize_company_id(company_id), normalize_value(value)]
        end
      end

      def single_entry?(manufacturer_data)
        manufacturer_data.is_a?(Hash) &&
          ENTRY_KEYS.any? { |key| manufacturer_data.key?(key) || manufacturer_data.key?(key.to_s) }
      end

      def normalize_entry(entry)
        [normalize_company_id(entry_company_id(entry)), normalize_value(entry_value(entry))]
      end

      def entry_company_id(entry)
        ENTRY_KEYS.each do |key|
          return entry[key] if entry.key?(key)
          return entry[key.to_s] if entry.key?(key.to_s)
        end
      end

      def entry_value(entry)
        VALUE_KEYS.each do |key|
          return entry[key] if entry.key?(key)
          return entry[key.to_s] if entry.key?(key.to_s)
        end
      end

      def normalize_company_id(company_id)
        Integer(company_id)
      rescue ArgumentError, TypeError
        raise Errors::BlueRuviaError, "Invalid manufacturer company identifier: #{company_id.inspect}"
      end

      def normalize_value(value)
        return nil if value.nil?
        return value.pack('C*') if value.is_a?(Array)

        value.to_s
      end
    end
  end

  class RequestDeviceOptions
    FILTER_KEY_ALIASES = {
      manufacturer_data: %w[manufacturerData],
      name_prefix: %w[namePrefix]
    }.freeze

    attr_reader :filters, :optional_services, :accept_all_devices

    # @param filters [Array<Hash>, nil]
    # @param optional_services [Array<String>]
    # @param accept_all_devices [Boolean]
    def initialize(filters: nil, optional_services: [], accept_all_devices: false)
      @filters = normalize_filters(filters)
      @optional_services = normalize_services(optional_services)
      @accept_all_devices = accept_all_devices
      validate!
    end

    # @param device_info [Hash] with :name, :services keys
    # @return [Boolean]
    def matches?(device_info)
      return true if @accept_all_devices

      @filters.any? { |filter| matches_filter?(filter, device_info) }
    end

    # @return [Array<String>] services available through GATT after selection
    def allowed_services
      filter_services = Array(@filters).flat_map { |filter| filter.fetch(:services, []) }
      (filter_services + @optional_services).uniq
    end

    private

    def validate!
      if @accept_all_devices && @filters
        raise Errors::BlueRuviaError, 'Cannot specify both filters and accept_all_devices'
      end

      if !@accept_all_devices && @filters.nil?
        raise Errors::BlueRuviaError, 'Must specify either filters or accept_all_devices'
      end

      raise Errors::BlueRuviaError, 'Filters array must not be empty' if @filters && @filters.empty?
    end

    def matches_filter?(filter, device_info)
      matches_services?(filter, device_info) &&
        matches_name?(filter, device_info) &&
        matches_name_prefix?(filter, device_info) &&
        matches_manufacturer_data?(filter, device_info)
    end

    def matches_services?(filter, device_info)
      return true unless filter[:services]

      required = filter[:services]
      available = device_info[:services] || []
      (required - available).empty?
    end

    def matches_name?(filter, device_info)
      return true unless filter[:name]

      device_info[:name] == filter[:name]
    end

    def matches_name_prefix?(filter, device_info)
      return true unless filter[:name_prefix]

      device_info[:name]&.start_with?(filter[:name_prefix])
    end

    def matches_manufacturer_data?(filter, device_info)
      ManufacturerDataMatcher.matches?(filter[:manufacturer_data], device_info[:manufacturer_data])
    end

    def normalize_filters(filters)
      return nil if filters.nil?

      filters.map { |filter| normalize_filter(filter) }
    end

    def normalize_filter(filter)
      {
        services: normalize_services(filter_value(filter, :services)),
        name: filter_value(filter, :name),
        name_prefix: filter_value(filter, :name_prefix),
        manufacturer_data: ManufacturerDataMatcher.normalize(filter_value(filter, :manufacturer_data))
      }.compact
    end

    def filter_value(filter, key)
      candidate_keys(key).each do |candidate|
        return filter[candidate] if filter.key?(candidate)
      end
      nil
    end

    def candidate_keys(key)
      [key, key.to_s, *FILTER_KEY_ALIASES.fetch(key, [])]
    end

    def normalize_services(services)
      Array(services).map { |service| UUID.canonical(service) }
    end
  end
end
