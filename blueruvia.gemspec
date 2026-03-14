# frozen_string_literal: true

require_relative 'lib/blueruvia/version'

Gem::Specification.new do |spec|
  spec.name = 'blueruvia'
  spec.version = BlueRuvia::VERSION
  spec.authors = ['Yudai Takada']
  spec.email = ['t.yudai92@gmail.com']

  spec.summary = 'Web Bluetooth API-style BLE interface for Ruby'
  spec.description = 'BlueRuvia provides a Web Bluetooth API-inspired interface for interacting with ' \
                     'Bluetooth Low Energy (BLE) devices from Ruby. It supports GATT operations including ' \
                     'device scanning, connection management, service discovery, and characteristic ' \
                     'read/write/notify via platform-native adapters (BlueZ on Linux, with CoreBluetooth ' \
                     'scaffolding planned for macOS).'
  spec.homepage = 'https://github.com/ydah/blueruvia'
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 3.2.0'

  spec.metadata['allowed_push_host'] = 'https://rubygems.org'
  spec.metadata['homepage_uri'] = spec.homepage
  spec.metadata['source_code_uri'] = 'https://github.com/ydah/blueruvia/tree/main'
  spec.metadata['bug_tracker_uri'] = 'https://github.com/ydah/blueruvia/issues'
  spec.metadata['changelog_uri'] = 'https://github.com/ydah/blueruvia/blob/main/CHANGELOG.md'
  spec.metadata['rubygems_mfa_required'] = 'true'

  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    tracked_files = ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        f.start_with?(*%w[bin/ Gemfile .gitignore .rspec spec/ .github/ .idea/])
    end

    tracked_files.select { |f| File.file?(f) }
  end
  spec.bindir = 'exe'
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ['lib']

  spec.add_dependency 'concurrent-ruby', '~> 1.2'
end
