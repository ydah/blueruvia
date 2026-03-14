# frozen_string_literal: true

require_relative 'base'

module BlueRuvia
  module Adapters
    class CoreBluetooth < Base
      require_relative 'core_bluetooth/ffi_bindings'
      require_relative 'core_bluetooth/delegate_proxy'

      UNSUPPORTED_MESSAGE = 'CoreBluetooth adapter is scaffolded but not yet implemented'

      Base.instance_methods(false).each do |method_name|
        define_method(method_name) do |*_args, **_kwargs, &_block|
          raise Errors::NotSupportedError, UNSUPPORTED_MESSAGE
        end
      end
    end
  end
end
