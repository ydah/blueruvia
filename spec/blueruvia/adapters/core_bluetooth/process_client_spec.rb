# frozen_string_literal: true

require 'json'
require 'stringio'
require 'blueruvia/adapters/core_bluetooth'

# rubocop:disable RSpec/ExampleLength, RSpec/MultipleMemoizedHelpers
RSpec.describe BlueRuvia::Adapters::CoreBluetooth::ProcessClient do
  subject(:client) do
    described_class.new(
      delegate_proxy: delegate_proxy,
      runtime: runtime,
      process_runner: process_runner,
      logger: logger
    )
  end

  let(:delegate_proxy) { BlueRuvia::Adapters::CoreBluetooth::DelegateProxy.new }
  let(:runtime) { { env: {}, command: %w[swift helper.swift] } }
  let(:logger) { Logger.new(StringIO.new) }

  let(:stdin_reader) { IO.pipe }
  let(:stdout_reader) { IO.pipe }
  let(:stderr_reader) { IO.pipe }
  let(:wait_thread) { instance_double(Process::Waiter, alive?: true, value: nil) }

  let(:process_runner) do
    lambda do |_env, *_command|
      [stdin_reader.last, stdout_reader.first, stderr_reader.first, wait_thread]
    end
  end

  after do
    client.close
    [stdin_reader.first, stdout_reader.last, stderr_reader.last].each do |io|
      io.close unless io.closed?
    end
  end

  describe '#request' do
    it 'writes requests and resolves responses from the helper process' do
      result_thread = Thread.new do
        client.request('ping', { 'value' => 1 }, timeout: 1)
      end

      request = JSON.parse(stdin_reader.first.gets)
      expect(request).to include('action' => 'ping', 'params' => { 'value' => 1 })

      stdout_reader.last.puts(
        JSON.generate(
          'type' => 'response',
          'id' => request.fetch('id'),
          'result' => { 'ok' => true }
        )
      )

      expect(result_thread.value).to eq('ok' => true)
    end

    it 'dispatches helper events to the delegate proxy while waiting for a response' do
      events = []
      delegate_proxy.subscribe_scan { |payload| events << payload }

      result_thread = Thread.new do
        client.request('scan', {}, timeout: 1)
      end

      request = JSON.parse(stdin_reader.first.gets)

      stdout_reader.last.puts(
        JSON.generate(
          'type' => 'event',
          'name' => 'device_found',
          'payload' => { 'address' => 'device-1' }
        )
      )
      stdout_reader.last.puts(
        JSON.generate(
          'type' => 'response',
          'id' => request.fetch('id'),
          'result' => []
        )
      )

      expect(result_thread.value).to eq([])
      expect(events).to eq([{ 'address' => 'device-1' }])
    end

    it 'sends a cancel request when the helper times out' do
      expect { client.request('slow', {}, timeout: 0.01) }
        .to raise_error(BlueRuvia::Errors::TimeoutError, /slow/)

      request = JSON.parse(stdin_reader.first.gets)
      cancel = JSON.parse(stdin_reader.first.gets)

      expect(cancel).to include(
        'action' => 'cancel',
        'params' => { 'request_id' => request.fetch('id') }
      )
    end
  end
end
# rubocop:enable RSpec/ExampleLength, RSpec/MultipleMemoizedHelpers
