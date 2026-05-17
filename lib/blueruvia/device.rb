# frozen_string_literal: true

module BlueRuvia
  class Device
    include Events::Emitter

    attr_reader :id, :name, :address, :rssi, :last_seen_at

    # @param id [String] device identifier
    # @param name [String, nil] device name
    # @param address [String] MAC address
    # @param adapter [Adapters::Base, nil] platform adapter
    def initialize(id:, address:, name: nil, adapter: nil, allowed_services: nil)
      @id = id
      @name = name
      @address = address
      @adapter = adapter
      @connected = false
      @rssi = nil
      @manufacturer_data = {}
      @service_uuids = []
      @last_seen_at = nil
      @allowed_services = allowed_services&.uniq
    end

    # @return [GATT::Server]
    def gatt
      @gatt ||= GATT::Server.new(device: self)
    end

    # @return [Boolean]
    def connected?
      @connected
    end

    # @return [Hash{Integer => String}]
    def manufacturer_data
      @manufacturer_data.dup
    end

    # @return [Array<String>]
    def service_uuids
      @service_uuids.dup
    end

    # @return [Hash]
    def advertisement_data
      {
        name: @name,
        rssi: @rssi,
        service_uuids: service_uuids,
        manufacturer_data: manufacturer_data,
        last_seen_at: @last_seen_at
      }
    end

    # @return [self]
    def forget!
      BlueRuvia::Bluetooth.send(:forget_device, self)
      self
    end

    # @return [String]
    def to_s
      "#<BlueRuvia::Device name=#{@name.inspect} address=#{@address}>"
    end

    alias inspect to_s

    private

    attr_reader :adapter
    attr_writer :connected

    def mark_connected!
      @connected = true
    end

    def mark_disconnected!
      @connected = false
    end

    def handle_disconnection!
      return unless connected?

      mark_disconnected!
      emit(:gatt_server_disconnected, self)
      emit(:disconnected, self)
    end

    def update_advertisement_data!(
      name: nil,
      rssi: nil,
      service_uuids: nil,
      manufacturer_data: nil,
      last_seen_at: Time.now
    )
      @name = name unless name.nil?
      @rssi = rssi unless rssi.nil?
      @service_uuids = service_uuids.uniq unless service_uuids.nil?
      @manufacturer_data = manufacturer_data unless manufacturer_data.nil?
      @last_seen_at = last_seen_at
      emit(:advertisement_received, self)
      self
    end

    def grant_services!(service_uuids)
      return if @allowed_services.nil?

      @allowed_services |= service_uuids
    end

    def grant_all_services!
      @allowed_services = nil
    end

    def allowed_service?(uuid)
      return true if @allowed_services.nil?

      @allowed_services.include?(UUID.canonical(uuid))
    end

    def restrict_services(services)
      return services if @allowed_services.nil?

      services.select { |service| @allowed_services.include?(UUID.canonical(service[:uuid])) }
    end
  end
end
