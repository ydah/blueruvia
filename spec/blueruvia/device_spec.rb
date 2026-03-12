# frozen_string_literal: true

RSpec.describe BlueRuvia::Device do
  subject(:device) { described_class.new(id: '1', name: 'TestDevice', address: 'AA:BB:CC:DD:EE:FF') }

  describe '#id' do
    it 'returns the device id' do
      expect(device.id).to eq('1')
    end
  end

  describe '#name' do
    it 'returns the device name' do
      expect(device.name).to eq('TestDevice')
    end

    context 'when name is nil' do
      subject(:device) { described_class.new(id: '1', address: 'AA:BB:CC:DD:EE:FF') }

      it 'returns nil' do
        expect(device.name).to be_nil
      end
    end
  end

  describe '#address' do
    it 'returns the MAC address' do
      expect(device.address).to eq('AA:BB:CC:DD:EE:FF')
    end
  end

  describe '#gatt' do
    it 'returns a GATT::Server' do
      expect(device.gatt).to be_a(BlueRuvia::GATT::Server)
    end

    it 'returns the same instance on subsequent calls' do
      expect(device.gatt).to equal(device.gatt)
    end
  end

  describe '#connected?' do
    it 'defaults to false' do
      expect(device).not_to be_connected
    end
  end

  describe '#rssi' do
    it 'returns nil as stub' do
      expect(device.rssi).to be_nil
    end
  end

  describe '#to_s' do
    it 'includes name and address' do
      expect(device.to_s).to include('TestDevice')
      expect(device.to_s).to include('AA:BB:CC:DD:EE:FF')
    end
  end

  describe '#inspect' do
    it 'returns the same as to_s' do
      expect(device.inspect).to eq(device.to_s)
    end
  end

  it 'includes Events::Emitter' do
    expect(device).to respond_to(:on, :off, :emit)
  end
end
