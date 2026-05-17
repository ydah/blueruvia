# frozen_string_literal: true

RSpec.describe BlueRuvia::UUID do
  describe '.canonical' do
    it 'resolves a service name to full UUID' do
      expect(described_class.canonical('heart_rate')).to eq('0000180d-0000-1000-8000-00805f9b34fb')
    end

    it 'resolves a characteristic name to full UUID' do
      expect(described_class.canonical('battery_level')).to eq('00002a19-0000-1000-8000-00805f9b34fb')
    end

    it 'resolves a 16-bit hex string to full UUID' do
      expect(described_class.canonical('180d')).to eq('0000180d-0000-1000-8000-00805f9b34fb')
    end

    it 'resolves an integer assigned number to full UUID' do
      expect(described_class.canonical(0x180d)).to eq('0000180d-0000-1000-8000-00805f9b34fb')
    end

    it 'resolves a 0x-prefixed assigned number to full UUID' do
      expect(described_class.canonical('0x180d')).to eq('0000180d-0000-1000-8000-00805f9b34fb')
    end

    it 'resolves a 32-bit hex string to full UUID' do
      expect(described_class.canonical('12345678')).to eq('12345678-0000-1000-8000-00805f9b34fb')
    end

    it 'resolves symbol names' do
      expect(described_class.canonical(:heart_rate)).to eq('0000180d-0000-1000-8000-00805f9b34fb')
    end

    it 'passes through a full 128-bit UUID' do
      uuid = '12345678-1234-1234-1234-123456789abc'
      expect(described_class.canonical(uuid)).to eq(uuid)
    end

    it 'downcases a full UUID' do
      expect(described_class.canonical('0000180D-0000-1000-8000-00805F9B34FB'))
        .to eq('0000180d-0000-1000-8000-00805f9b34fb')
    end

    it 'raises NotFoundError for unknown names' do
      expect { described_class.canonical('unknown_service') }
        .to raise_error(BlueRuvia::Errors::NotFoundError)
    end

    it 'raises NotFoundError for out-of-range assigned numbers' do
      expect { described_class.canonical(0x1_0000_0000) }
        .to raise_error(BlueRuvia::Errors::NotFoundError)
    end

    context 'with all standard service UUIDs' do
      {
        'generic_access' => '00001800-0000-1000-8000-00805f9b34fb',
        'generic_attribute' => '00001801-0000-1000-8000-00805f9b34fb',
        'heart_rate' => '0000180d-0000-1000-8000-00805f9b34fb',
        'battery_service' => '0000180f-0000-1000-8000-00805f9b34fb',
        'device_information' => '0000180a-0000-1000-8000-00805f9b34fb',
        'blood_pressure' => '00001810-0000-1000-8000-00805f9b34fb',
        'health_thermometer' => '00001809-0000-1000-8000-00805f9b34fb',
        'tx_power' => '00001804-0000-1000-8000-00805f9b34fb',
        'current_time' => '00001805-0000-1000-8000-00805f9b34fb',
        'environmental_sensing' => '0000181a-0000-1000-8000-00805f9b34fb'
      }.each do |name, expected_uuid|
        it "resolves #{name}" do
          expect(described_class.canonical(name)).to eq(expected_uuid)
        end
      end
    end

    context 'with all standard characteristic UUIDs' do
      {
        'heart_rate_measurement' => '00002a37-0000-1000-8000-00805f9b34fb',
        'battery_level' => '00002a19-0000-1000-8000-00805f9b34fb',
        'device_name' => '00002a00-0000-1000-8000-00805f9b34fb',
        'appearance' => '00002a01-0000-1000-8000-00805f9b34fb',
        'manufacturer_name_string' => '00002a29-0000-1000-8000-00805f9b34fb',
        'model_number_string' => '00002a24-0000-1000-8000-00805f9b34fb',
        'serial_number_string' => '00002a25-0000-1000-8000-00805f9b34fb',
        'temperature_measurement' => '00002a1c-0000-1000-8000-00805f9b34fb'
      }.each do |name, expected_uuid|
        it "resolves #{name}" do
          expect(described_class.canonical(name)).to eq(expected_uuid)
        end
      end
    end
  end

  describe '.service_name' do
    it 'returns the name for a known UUID' do
      expect(described_class.service_name('0000180d-0000-1000-8000-00805f9b34fb')).to eq('heart_rate')
    end

    it 'returns nil for an unknown UUID' do
      expect(described_class.service_name('0000ffff-0000-1000-8000-00805f9b34fb')).to be_nil
    end

    it 'is aliased as name and assigned_name' do
      uuid = '0000180d-0000-1000-8000-00805f9b34fb'

      expect([described_class.name(uuid), described_class.assigned_name(uuid)]).to eq(%w[heart_rate heart_rate])
    end

    it 'accepts assigned number inputs' do
      expect([described_class.service_name('180d'), described_class.service_name(0x2a19)])
        .to eq(%w[heart_rate battery_level])
    end
  end
end
