# frozen_string_literal: true

# rubocop:disable RSpec/VerifiedDoubles
require 'blueruvia/adapters/bluez'

RSpec.describe BlueRuvia::Adapters::BlueZ::DBusConnection do
  subject(:connection) { described_class.new }

  let(:bus) { double('Bus') }
  let(:service) { double('Service') }
  let(:proxy_object) { double('ProxyObject', introspect: nil) }
  let(:interface_proxy) { double('InterfaceProxy') }

  before do
    connection.instance_variable_set(:@bus, bus)
    allow(bus).to receive(:[]).with(described_class::BLUEZ_SERVICE).and_return(service)
    allow(service).to receive(:[]).with('/test').and_return(proxy_object)
    allow(proxy_object).to receive(:[]).with('org.test.Interface').and_return(interface_proxy)
    allow(proxy_object).to receive(:[]).with('org.bluez.Adapter1').and_return(interface_proxy)
  end

  describe '#proxy_object' do
    it 'returns an introspected proxy object' do
      expect(connection.proxy_object('/test')).to eq(proxy_object)
      expect(proxy_object).to have_received(:introspect)
    end
  end

  describe '#bus' do
    before do
      connection.instance_variable_set(:@bus, nil)
    end

    it 'raises a helpful error when the ruby-dbus gem is unavailable' do
      allow(Kernel).to receive(:require).with('dbus').and_raise(LoadError, 'cannot load such file -- dbus')

      expect { connection.bus }
        .to raise_error(
          BlueRuvia::Errors::AdapterNotFoundError,
          "ruby-dbus gem is required for BlueZ adapter. Add gem 'ruby-dbus', require: 'dbus' to your Gemfile."
        )
    end
  end

  describe '#proxy' do
    it 'returns an interface proxy from the object' do
      expect(connection.proxy('/test', 'org.test.Interface')).to eq(interface_proxy)
    end
  end

  describe '#adapter_proxy' do
    it 'returns the adapter interface' do
      expect(connection.adapter_proxy('/test')).to eq(interface_proxy)
    end
  end

  describe '#add_match_rule' do
    it 'registers a match rule and forwards signal parameters' do
      callback = nil
      allow(bus).to receive(:add_match) do |_rule, &block|
        callback = block
      end
      message = double('Message', params: ['payload'], path: '/test')
      interface = 'org.test.Interface'
      received_args = nil
      received_path = nil

      connection.add_match_rule(path: '/test', interface: interface, signal_name: 'Changed') do |args, path|
        received_args = args
        received_path = path
      end
      callback.call(message)

      expect(received_args).to eq(['payload'])
      expect(received_path).to eq('/test')
    end

    it 'can register a path namespace match rule' do
      allow(bus).to receive(:add_match)

      rule = connection.add_match_rule(
        path: '/org/bluez/hci0',
        interface: 'org.freedesktop.DBus.Properties',
        signal_name: 'PropertiesChanged',
        path_namespace: true
      ) { nil }

      expect(rule).to include("path_namespace='/org/bluez/hci0'")
    end
  end

  describe '#remove_match_rule' do
    it 'removes a match rule from the bus' do
      allow(bus).to receive(:remove_match)

      connection.remove_match_rule('rule')

      expect(bus).to have_received(:remove_match).with('rule')
    end
  end

  describe '#process' do
    it 'processes pending D-Bus messages when supported' do
      allow(bus).to receive(:process)

      connection.process

      expect(bus).to have_received(:process)
    end
  end
end

# rubocop:enable RSpec/VerifiedDoubles
