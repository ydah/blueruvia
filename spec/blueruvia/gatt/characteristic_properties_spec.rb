# frozen_string_literal: true

RSpec.describe BlueRuvia::GATT::CharacteristicProperties do
  describe 'with no flags' do
    subject(:properties) { described_class.new }

    it 'defaults all flags to false' do
      expect(properties.read?).to be false
      expect(properties.write?).to be false
      expect(properties.notify?).to be false
    end
  end

  describe 'with specific flags' do
    subject(:properties) { described_class.new(read: true, write: true, notify: true) }

    it 'sets specified flags to true' do
      expect(properties.read?).to be true
      expect(properties.write?).to be true
      expect(properties.notify?).to be true
    end

    it 'keeps unset flags as false' do
      expect(properties.broadcast?).to be false
      expect(properties.indicate?).to be false
    end
  end

  describe '#to_a' do
    it 'returns array of enabled flags' do
      properties = described_class.new(read: true, notify: true)
      expect(properties.to_a).to contain_exactly(:read, :notify)
    end

    it 'returns empty array when no flags set' do
      expect(described_class.new.to_a).to eq([])
    end
  end

  describe 'all property flags' do
    BlueRuvia::GATT::CharacteristicProperties::PROPERTY_FLAGS.each do |flag|
      it "responds to #{flag}?" do
        expect(described_class.new).to respond_to(:"#{flag}?")
      end
    end
  end
end
