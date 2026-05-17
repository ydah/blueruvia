# frozen_string_literal: true

require 'bundler/gem_tasks'
require 'rbconfig'
require 'rspec/core/rake_task'
require 'rubocop/rake_task'
require 'tmpdir'
require_relative 'lib/blueruvia/version'

RSpec::Core::RakeTask.new(:spec)
RuboCop::RakeTask.new

namespace :examples do
  desc 'Check example scripts for Ruby syntax errors'
  task :syntax do
    Dir['examples/*.rb'].each do |example|
      sh RbConfig.ruby, '-c', example
    end
  end
end

namespace :package do
  desc 'Build the gem, install it into a temporary GEM_HOME, and require it'
  task verify: :build do
    gem_path = File.expand_path("pkg/blueruvia-#{BlueRuvia::VERSION}.gem", __dir__)

    Dir.mktmpdir('blueruvia-gem-home') do |gem_home|
      gem_path_env = ([gem_home] + Gem.path).join(File::PATH_SEPARATOR)
      env = { 'GEM_HOME' => gem_home, 'GEM_PATH' => gem_path_env }

      Bundler.with_unbundled_env do
        sh env, 'gem', 'install', '--local', gem_path, '--no-document'
        sh env, RbConfig.ruby, '-e', packaged_require_check
      end
    end
  end
end

def packaged_require_check
  "gem 'blueruvia', '#{BlueRuvia::VERSION}'; " \
    "require 'blueruvia'; " \
    "abort('unexpected version') unless BlueRuvia::VERSION == '#{BlueRuvia::VERSION}'"
end

task default: %i[rubocop spec examples:syntax]
