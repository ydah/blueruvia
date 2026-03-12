# frozen_string_literal: true

RSpec.describe BlueRuvia::GATT::Descriptor do
  let(:device) { BlueRuvia::Device.new(id: '1', name: 'Test', address: 'AA:BB:CC:DD:EE:FF') }
  let(:service) do
    BlueRuvia::GATT::Service.new(uuid: '0000180d-0000-1000-8000-00805f9b34fb', device: device)
  end
  let(:characteristic) do
    BlueRuvia::GATT::Characteristic.new(uuid: '00002a37-0000-1000-8000-00805f9b34fb', service: service)
  end
  let(:descriptor) { described_class.new(uuid: '00002902-0000-1000-8000-00805f9b34fb', characteristic: characteristic) }

  describe '#uuid' do
    it 'returns the UUID' do
      expect(descriptor.uuid).to eq('00002902-0000-1000-8000-00805f9b34fb')
    end
  end

  describe '#characteristic' do
    it 'returns the associated characteristic' do
      expect(descriptor.characteristic).to eq(characteristic)
    end
  end

  describe '#value' do
    it 'defaults to nil' do
      expect(descriptor.value).to be_nil
    end
  end

  describe '#read_value' do
    it 'raises NotSupportedError without adapter' do
      expect { descriptor.read_value }.to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end

  describe '#write_value' do
    it 'raises NotSupportedError without adapter' do
      expect { descriptor.write_value('data') }.to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end
end
