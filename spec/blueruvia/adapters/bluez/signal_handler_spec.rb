# frozen_string_literal: true

# rubocop:disable RSpec/VerifiedDoubles
require 'blueruvia/adapters/bluez'

RSpec.describe BlueRuvia::Adapters::BlueZ::SignalHandler do
  subject(:handler) { described_class.new(dbus_connection) }

  let(:dbus_connection) { instance_double(BlueRuvia::Adapters::BlueZ::DBusConnection) }
  let(:thread_pool) { double('ThreadPool') }

  before do
    handler.instance_variable_set(:@thread_pool, thread_pool)
    allow(thread_pool).to receive(:post).and_yield
    allow(thread_pool).to receive(:shutdown)
    allow(dbus_connection).to receive(:add_match_rule).and_return('rule')
    allow(dbus_connection).to receive(:remove_match_rule)
  end

  describe '#subscribe and #dispatch' do
    it 'registers one D-Bus match rule and dispatches to all matching callbacks' do
      received = []

      handler.subscribe('/test', 'org.test.Interface', 'Changed') { |args| received << [:first, args] }
      handler.subscribe('/test', 'org.test.Interface', 'Changed') { |args| received << [:second, args] }
      handler.dispatch('/test', 'org.test.Interface', 'Changed', ['payload'])

      expect(dbus_connection).to have_received(:add_match_rule).once
      expect(received).to eq([
                               [:first, ['payload']],
                               [:second, ['payload']]
                             ])
    end

    it 'dispatches namespace subscriptions for descendant paths with the signal path' do
      received = []

      handler.subscribe('/org/bluez/hci0', 'org.test.Interface', 'Changed', path_namespace: true) do |args, path|
        received << [args, path]
      end
      handler.dispatch('/org/bluez/hci0/dev_AA_BB', 'org.test.Interface', 'Changed', ['payload'])

      expect(dbus_connection).to have_received(:add_match_rule).with(
        path: '/org/bluez/hci0',
        interface: 'org.test.Interface',
        signal_name: 'Changed',
        path_namespace: true
      )
      expect(received).to eq([[['payload'], '/org/bluez/hci0/dev_AA_BB']])
    end
  end

  describe '#unsubscribe' do
    it 'removes the match rule when the last subscription is removed' do
      first = handler.subscribe('/test', 'org.test.Interface', 'Changed') { |_args| nil }
      second = handler.subscribe('/test', 'org.test.Interface', 'Changed') { |_args| nil }

      handler.unsubscribe(first)
      handler.unsubscribe(second)

      expect(dbus_connection).to have_received(:remove_match_rule).with('rule')
    end
  end

  describe '#unsubscribe_all' do
    it 'removes all subscriptions' do
      handler.subscribe('/test', 'org.test.Interface', 'Changed') { |_args| nil }
      handler.subscribe('/other', 'org.test.Interface', 'Changed') { |_args| nil }

      handler.unsubscribe_all

      expect(dbus_connection).to have_received(:remove_match_rule).twice
    end
  end

  describe '#close' do
    it 'removes subscriptions and shuts down the thread pool' do
      handler.subscribe('/test', 'org.test.Interface', 'Changed') { |_args| nil }

      handler.close

      expect(dbus_connection).to have_received(:remove_match_rule).with('rule')
      expect(thread_pool).to have_received(:shutdown)
    end
  end
end

# rubocop:enable RSpec/VerifiedDoubles
