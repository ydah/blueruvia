# frozen_string_literal: true

RSpec.describe BlueRuvia::GATT::Server do
  let(:adapter) { nil }
  let(:device) { BlueRuvia::Device.new(id: '1', name: 'Test', address: 'AA:BB:CC:DD:EE:FF', adapter: adapter) }
  let(:server) { device.gatt }

  describe '#device' do
    it 'returns the associated device' do
      expect(server.device).to eq(device)
    end
  end

  describe '#connect' do
    context 'without adapter' do
      it 'raises NotSupportedError' do
        expect { server.connect }.to raise_error(BlueRuvia::Errors::NotSupportedError)
      end
    end
  end

  describe '#disconnect' do
    context 'without adapter' do
      it 'raises NotSupportedError' do
        expect { server.disconnect }.to raise_error(BlueRuvia::Errors::NotSupportedError)
      end
    end
  end

  describe '#connected?' do
    it 'delegates to device' do
      expect(server.connected?).to be false
    end
  end

  describe '#get_primary_service' do
    context 'without adapter' do
      it 'raises InvalidStateError when not connected' do
        expect { server.get_primary_service('heart_rate') }
          .to raise_error(BlueRuvia::Errors::InvalidStateError)
      end
    end
  end

  describe '#get_primary_services' do
    context 'without adapter' do
      it 'raises InvalidStateError when not connected' do
        expect { server.get_primary_services }
          .to raise_error(BlueRuvia::Errors::InvalidStateError)
      end
    end
  end
end
