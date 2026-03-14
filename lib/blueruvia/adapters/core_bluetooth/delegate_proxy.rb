# frozen_string_literal: true

module BlueRuvia
  module Adapters
    class CoreBluetooth
      class DelegateProxy
        def initialize(*)
          raise Errors::NotSupportedError, CoreBluetooth::UNSUPPORTED_MESSAGE
        end
      end
    end
  end
end
