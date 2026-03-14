# frozen_string_literal: true

module BlueRuvia
  module Adapters
    class CoreBluetooth
      module FFIBindings
        def self.load!
          raise Errors::NotSupportedError, CoreBluetooth::UNSUPPORTED_MESSAGE
        end
      end
    end
  end
end
