# frozen_string_literal: true

RSpec.describe BlueRuvia::GATT::Service do
  let(:device) { BlueRuvia::Device.new(id: '1', name: 'Test', address: 'AA:BB:CC:DD:EE:FF') }
  let(:service) { described_class.new(uuid: '0000180d-0000-1000-8000-00805f9b34fb', device: device) }

  describe '#uuid' do
    it 'returns the service UUID' do
      expect(service.uuid).to eq('0000180d-0000-1000-8000-00805f9b34fb')
    end
  end

  describe '#primary?' do
    it 'defaults to true' do
      expect(service).to be_primary
    end

    context 'when set to false' do
      let(:service) { described_class.new(uuid: 'test', primary: false, device: device) }

      it 'returns false' do
        expect(service).not_to be_primary
      end
    end
  end

  describe '#device' do
    it 'returns the associated device' do
      expect(service.device).to eq(device)
    end
  end

  describe '#get_characteristic' do
    it 'raises NotSupportedError without adapter' do
      expect { service.get_characteristic('heart_rate_measurement') }
        .to raise_error(BlueRuvia::Errors::NotSupportedError)
    end
  end

  describe '#get_included_services' do
    it 'returns empty array' do
      expect(service.get_included_services).to eq([])
    end
  end
end
