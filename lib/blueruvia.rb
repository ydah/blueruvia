# frozen_string_literal: true

require_relative 'blueruvia/version'
require_relative 'blueruvia/configuration'
require_relative 'blueruvia/errors'
require_relative 'blueruvia/uuid'
require_relative 'blueruvia/events/emitter'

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
