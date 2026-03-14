# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'
require 'blueruvia/adapters/core_bluetooth'

# rubocop:disable RSpec/ExampleLength
RSpec.describe BlueRuvia::Adapters::CoreBluetooth::FFIBindings do
  describe '.load!' do
    it 'returns the helper command and module cache env on macOS' do
      cache_root = Dir.mktmpdir('blueruvia-cache')
      helper_script = File.join(cache_root, 'helper.swift')
      File.write(helper_script, "print(\"ok\")\n")

      allow(described_class).to receive_messages(
        darwin?: true,
        ensure_ffi_loaded!: true
      )

      runtime = described_class.load!(
        cache_root: cache_root,
        helper_script_path: helper_script,
        swift_executable: 'swift'
      )

      expect(runtime).to eq(
        command: ['swift', helper_script],
        env: {
          'CLANG_MODULE_CACHE_PATH' => cache_root,
          'SWIFT_MODULECACHE_PATH' => cache_root
        }
      )
    ensure
      FileUtils.rm_rf(cache_root)
    end

    it 'raises on unsupported platforms' do
      allow(described_class).to receive(:darwin?).and_return(false)

      expect { described_class.load! }
        .to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end
end
# rubocop:enable RSpec/ExampleLength
