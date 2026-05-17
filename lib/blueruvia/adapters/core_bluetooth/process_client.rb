# frozen_string_literal: true

require 'json'
require 'logger'
require 'open3'
require 'securerandom'
require 'timeout'

require_relative 'helper_runtime'

module BlueRuvia
  module Adapters
    class CoreBluetooth
      class ProcessClient # rubocop:disable Metrics/ClassLength
        class CommandError < StandardError
          attr_reader :code

          def initialize(code, message)
            @code = code
            super(message)
          end
        end

        def initialize(
          delegate_proxy:,
          runtime: nil,
          process_runner: Open3.method(:popen3),
          logger: nil
        )
          @delegate_proxy = delegate_proxy
          @runtime = runtime
          @process_runner = process_runner
          @logger = logger || BlueRuvia.configuration.logger
          @pending_requests = {}
          @mutex = Mutex.new
          @request_mutex = Mutex.new
          @closing = false
        end

        def request(action, params = {}, timeout:)
          @request_mutex.synchronize do
            request_id = SecureRandom.uuid
            queue = Queue.new

            ensure_process!
            @mutex.synchronize { @pending_requests[request_id] = queue }
            write_message('id' => request_id, 'action' => action, 'params' => params)
            result = wait_for_response(queue, request_id, action, timeout)
            raise result if result.is_a?(Exception)

            result
          ensure
            @mutex.synchronize { @pending_requests.delete(request_id) } if request_id
          end
        end

        def close
          @closing = true
          close_stream(@stdin)
          close_stream(@stdout)
          close_stream(@stderr)
          @wait_thread&.join(0.1)
          @stdout_thread&.join(0.1)
          @stderr_thread&.join(0.1)
          reset_process_state
        end

        private

        def ensure_process!
          return if process_alive?

          runtime = @runtime || HelperRuntime.load!
          @stdin, @stdout, @stderr, @wait_thr = @process_runner.call(runtime.fetch(:env), *runtime.fetch(:command))
          @closing = false
          start_output_threads
        rescue Errno::ENOENT => e
          raise Errors::AdapterNotFoundError, "Failed to launch CoreBluetooth helper: #{e.message}"
        end

        def process_alive?
          @wait_thr&.alive?
        end

        def write_message(message)
          @stdin.puts(JSON.generate(message))
          @stdin.flush
        rescue IOError, Errno::EPIPE => e
          fail_pending_requests(Errors::NetworkError.new("CoreBluetooth helper is unavailable: #{e.message}"))
          raise Errors::NetworkError, "CoreBluetooth helper is unavailable: #{e.message}"
        end

        def wait_for_response(queue, request_id, action, timeout)
          Timeout.timeout(timeout) { queue.pop }
        rescue Timeout::Error
          cancel_request(request_id)
          raise Errors::TimeoutError, "CoreBluetooth helper timed out while handling #{action}"
        end

        def cancel_request(request_id)
          write_message(
            'id' => SecureRandom.uuid,
            'action' => 'cancel',
            'params' => { 'request_id' => request_id }
          )
        rescue Errors::BlueRuviaError
          nil
        end

        def start_output_threads
          @stdout_thread = Thread.new { read_stdout }
          @stderr_thread = Thread.new { read_stderr }
          @wait_thread = Thread.new { watch_process }
        end

        def read_stdout
          while (line = @stdout.gets)
            handle_message(JSON.parse(line))
          end
        rescue JSON::ParserError => e
          fail_pending_requests(Errors::NetworkError.new("Invalid helper output: #{e.message}"))
        rescue IOError
          nil
        ensure
          unless @closing
            fail_pending_requests(Errors::NetworkError.new('CoreBluetooth helper terminated unexpectedly'))
          end
        end

        def read_stderr
          while (line = @stderr.gets)
            @logger.warn(line.strip)
          end
        rescue IOError
          nil
        end

        def watch_process
          @wait_thr.value
        rescue StandardError => e
          fail_pending_requests(Errors::NetworkError.new("CoreBluetooth helper crashed: #{e.message}"))
        end

        def handle_message(message)
          case message.fetch('type')
          when 'event'
            @delegate_proxy.dispatch(message)
          when 'response'
            resolve_pending_request(message.fetch('id'), message['result'])
          when 'error'
            error = message.fetch('error')
            resolve_pending_request(message.fetch('id'), CommandError.new(error.fetch('code'), error.fetch('message')))
          else
            @logger.warn("Unknown helper message: #{message.inspect}")
          end
        end

        def resolve_pending_request(request_id, result)
          @mutex.synchronize { @pending_requests[request_id] }&.push(result)
        end

        def fail_pending_requests(error)
          queues =
            @mutex.synchronize do
              queued_requests = @pending_requests.values
              @pending_requests.clear
              queued_requests
            end
          queues.each { |queue| queue.push(error) }
        end

        def close_stream(stream)
          stream.close unless stream.nil? || stream.closed?
        rescue IOError
          nil
        end

        def reset_process_state
          @stdin = nil
          @stdout = nil
          @stderr = nil
          @wait_thr = nil
          @stdout_thread = nil
          @stderr_thread = nil
          @wait_thread = nil
        end
      end
    end
  end
end
