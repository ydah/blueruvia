# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'

module BlueRuvia
  module Adapters
    class CoreBluetooth
      module FFIBindings
        module_function

        def load!(
          cache_root: default_cache_root,
          helper_script_path: helper_script,
          swift_executable: ENV.fetch('BLUERUVIA_SWIFT_EXECUTABLE', 'swift')
        )
          raise Errors::NotSupportedError, 'CoreBluetooth adapter is only available on macOS' unless darwin?

          ensure_ffi_loaded!
          unless File.file?(helper_script_path)
            raise Errors::AdapterNotFoundError, "CoreBluetooth helper not found: #{helper_script_path}"
          end

          FileUtils.mkdir_p(cache_root)

          runtime = {
            command: [swift_executable, helper_script_path],
            env: module_cache_environment(cache_root)
          }
          logger.debug("CoreBluetooth helper command: #{runtime[:command].join(' ')}")
          logger.debug("CoreBluetooth module cache: #{cache_root}")
          runtime
        end

        def module_cache_environment(cache_root = default_cache_root)
          {
            'CLANG_MODULE_CACHE_PATH' => cache_root,
            'SWIFT_MODULECACHE_PATH' => cache_root
          }
        end

        def helper_script
          File.expand_path('helper.swift', __dir__)
        end

        def default_cache_root
          ENV.fetch('BLUERUVIA_SWIFT_MODULE_CACHE', File.join(Dir.tmpdir, 'blueruvia-swift-module-cache'))
        end

        def darwin?
          /darwin/.match?(RUBY_PLATFORM)
        end

        def ensure_ffi_loaded!
          require 'ffi'
        rescue LoadError => e
          raise Errors::AdapterNotFoundError, "ffi gem is required for CoreBluetooth support: #{e.message}"
        end

        def logger
          BlueRuvia.configuration.logger
        end
      end
    end
  end
end
