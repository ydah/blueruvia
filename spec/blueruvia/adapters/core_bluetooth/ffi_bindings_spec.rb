# frozen_string_literal: true

require 'blueruvia/adapters/core_bluetooth'

RSpec.describe BlueRuvia::Adapters::CoreBluetooth::FFIBindings do
  it 'is kept as a compatibility alias for HelperRuntime' do
    expect(described_class).to equal(BlueRuvia::Adapters::CoreBluetooth::HelperRuntime)
  end
end
