# frozen_string_literal: true

module BlueRuvia
  class Device
    include Events::Emitter

    attr_reader :id, :name, :address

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
    end

    # @return [GATT::Server]
    def gatt
      @gatt ||= GATT::Server.new(device: self)
    end

    # @return [Boolean]
    def connected?
      @connected
    end

    # @return [Integer, nil]
    def rssi
      nil
    end

    # @return [String]
    def to_s
      "#<BlueRuvia::Device name=#{@name.inspect} address=#{@address}>"
    end

    alias inspect to_s

    private

    attr_reader :adapter
    attr_writer :connected
  end
end
