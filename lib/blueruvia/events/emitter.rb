# frozen_string_literal: true

module BlueRuvia
  module Events
    module Emitter
      # @param event_name [Symbol] the event to listen for
      # @param block [Proc] the callback
      # @return [self]
      def on(event_name, &block)
        raise ArgumentError, 'Event listener block is required' unless block

        synchronize_listeners do
          listeners = event_listeners[event_name]
          listeners << block unless listeners.include?(block)
        end
        self
      end

      # @param event_name [Symbol] the event to stop listening for
      # @param block [Proc] the callback to remove
      # @return [self]
      def off(event_name, &block)
        synchronize_listeners do
          if block
            event_listeners[event_name].delete(block)
          else
            event_listeners.delete(event_name)
          end
        end
        self
      end

      # @param event_name [Symbol] the event to listen for once
      # @param block [Proc] the callback
      # @return [self]
      def once(event_name, &block)
        raise ArgumentError, 'Event listener block is required' unless block

        wrapper = proc do |*args|
          off(event_name, &wrapper)
          block.call(*args)
        end
        on(event_name, &wrapper)
      end

      # @param event_name [Symbol] the event to emit
      # @param args [Array] arguments to pass to listeners
      # @return [void]
      def emit(event_name, *args)
        callbacks = synchronize_listeners { event_listeners[event_name].dup }
        callbacks.each do |callback|
          callback.call(*args)
        rescue StandardError => e
          BlueRuvia.configuration.logger.error("Event listener error for #{event_name}: #{e.message}")
        end
      end

      private

      def event_listeners
        @event_listeners ||= Hash.new { |h, k| h[k] = [] }
      end

      def listeners_mutex
        @listeners_mutex ||= Mutex.new
      end

      def synchronize_listeners(&)
        listeners_mutex.synchronize(&)
      end
    end
  end
end
