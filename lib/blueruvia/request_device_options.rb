# frozen_string_literal: true

module BlueRuvia
  class RequestDeviceOptions
    attr_reader :filters, :optional_services, :accept_all_devices

    # @param filters [Array<Hash>, nil]
    # @param optional_services [Array<String>]
    # @param accept_all_devices [Boolean]
    def initialize(filters: nil, optional_services: [], accept_all_devices: false)
      @filters = filters
      @optional_services = optional_services
      @accept_all_devices = accept_all_devices
      validate!
    end

    # @param device_info [Hash] with :name, :services keys
    # @return [Boolean]
    def matches?(device_info)
      return true if @accept_all_devices

      @filters.any? { |filter| matches_filter?(filter, device_info) }
    end

    private

    def validate!
      if @accept_all_devices && @filters
        raise Errors::BlueRuviaError, 'Cannot specify both filters and accept_all_devices'
      end

      if !@accept_all_devices && @filters.nil?
        raise Errors::BlueRuviaError, 'Must specify either filters or accept_all_devices'
      end

      raise Errors::BlueRuviaError, 'Filters array must not be empty' if @filters&.empty?
    end

    def matches_filter?(filter, device_info)
      matches_services?(filter, device_info) &&
        matches_name?(filter, device_info) &&
        matches_name_prefix?(filter, device_info)
    end

    def matches_services?(filter, device_info)
      return true unless filter[:services]

      required = filter[:services].map { |s| UUID.canonical(s) }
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
  end
end
