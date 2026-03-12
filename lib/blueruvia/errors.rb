# frozen_string_literal: true

module BlueRuvia
  module Errors
    class BlueRuviaError < StandardError; end

    class NotFoundError < BlueRuviaError
      def initialize(msg = 'The requested resource was not found')
        super
      end
    end

    class NotSupportedError < BlueRuviaError
      def initialize(msg = 'The operation is not supported')
        super
      end
    end

    class SecurityError < BlueRuviaError
      def initialize(msg = 'A security error occurred')
        super
      end
    end

    class NetworkError < BlueRuviaError
      def initialize(msg = 'A network error occurred')
        super
      end
    end

    class InvalidStateError < BlueRuviaError
      def initialize(msg = 'The object is in an invalid state')
        super
      end
    end

    class ConnectionError < BlueRuviaError
      def initialize(msg = 'Failed to connect to the device')
        super
      end
    end

    class TimeoutError < BlueRuviaError
      def initialize(msg = 'The operation timed out')
        super
      end
    end

    class AdapterNotFoundError < BlueRuviaError
      def initialize(msg = 'No Bluetooth adapter was found')
        super
      end
    end
  end
end
