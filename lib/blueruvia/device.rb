# frozen_string_literal: true

module BlueRuvia
  class Device
    include Events::Emitter

    attr_reader :id, :name, :address, :rssi

    # @param id [String] device identifier
    # @param name [String, nil] device name
    # @param address [String] MAC address
    # @param adapter [Adapters::Base, nil] platform adapter
    def initialize(id:, address:, name: nil, adapter: nil)
      @id = id
      @name = name
      @address = address
      @adapter = adapter
      @connected = false
      @rssi = nil
      @manufacturer_data = {}
    end

    # @return [GATT::Server]
    def gatt
      @gatt ||= GATT::Server.new(device: self)
    end

    # @return [Boolean]
    def connected?
      @connected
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

    def update_advertisement_data!(name: nil, rssi: nil, manufacturer_data: nil)
      @name = name unless name.nil?
      @rssi = rssi unless rssi.nil?
      @manufacturer_data = manufacturer_data unless manufacturer_data.nil?
      self
    end
  end
end
