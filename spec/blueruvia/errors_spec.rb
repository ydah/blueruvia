# frozen_string_literal: true

RSpec.describe BlueRuvia::Errors do
  describe BlueRuvia::Errors::BlueRuviaError do
    it 'inherits from StandardError' do
      expect(described_class.superclass).to eq(StandardError)
    end
  end

  describe BlueRuvia::Errors::NotFoundError do
    it 'has a default message' do
      expect(described_class.new.message).to eq('The requested resource was not found')
    end

    it 'accepts a custom message' do
      expect(described_class.new('custom').message).to eq('custom')
    end
  end

  describe BlueRuvia::Errors::NotSupportedError do
    it 'has a default message' do
      expect(described_class.new.message).to eq('The operation is not supported')
    end
  end

  describe BlueRuvia::Errors::SecurityError do
    it 'has a default message' do
      expect(described_class.new.message).to eq('A security error occurred')
    end
  end

  describe BlueRuvia::Errors::NetworkError do
    it 'has a default message' do
      expect(described_class.new.message).to eq('A network error occurred')
    end
  end

  describe BlueRuvia::Errors::InvalidStateError do
    it 'has a default message' do
      expect(described_class.new.message).to eq('The object is in an invalid state')
    end
  end

  describe BlueRuvia::Errors::ConnectionError do
    it 'has a default message' do
      expect(described_class.new.message).to eq('Failed to connect to the device')
    end
  end

  describe BlueRuvia::Errors::TimeoutError do
    it 'has a default message' do
      expect(described_class.new.message).to eq('The operation timed out')
    end
  end

  describe BlueRuvia::Errors::AdapterNotFoundError do
    it 'has a default message' do
      expect(described_class.new.message).to eq('No Bluetooth adapter was found')
    end
  end

  it 'all errors inherit from BlueRuviaError' do
    error_classes = [
      BlueRuvia::Errors::NotFoundError,
      BlueRuvia::Errors::NotSupportedError,
      BlueRuvia::Errors::SecurityError,
      BlueRuvia::Errors::NetworkError,
      BlueRuvia::Errors::InvalidStateError,
      BlueRuvia::Errors::ConnectionError,
      BlueRuvia::Errors::TimeoutError,
      BlueRuvia::Errors::AdapterNotFoundError
    ]

    error_classes.each do |klass|
      expect(klass.ancestors).to include(BlueRuvia::Errors::BlueRuviaError)
    end
  end
end
