# frozen_string_literal: true

require_relative 'blueruvia/version'
require_relative 'blueruvia/configuration'
require_relative 'blueruvia/errors'
require_relative 'blueruvia/uuid'
require_relative 'blueruvia/events/emitter'
require_relative 'blueruvia/adapters/base'
require_relative 'blueruvia/device'
require_relative 'blueruvia/request_device_options'
require_relative 'blueruvia/bluetooth'
require_relative 'blueruvia/gatt/server'
require_relative 'blueruvia/gatt/service'
require_relative 'blueruvia/gatt/characteristic'
require_relative 'blueruvia/gatt/characteristic_properties'
require_relative 'blueruvia/gatt/descriptor'

module BlueRuvia
  class << self
    def configure
      yield(configuration)
    end

    def configuration
      @configuration ||= Configuration.new
    end

    def reset_configuration!
      @configuration = Configuration.new
    end
  end
end
