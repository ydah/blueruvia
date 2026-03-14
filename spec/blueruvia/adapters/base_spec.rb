# frozen_string_literal: true

RSpec.describe BlueRuvia::Adapters::Base do
  subject(:adapter) { described_class.new }

  describe '#start_scan' do
    it 'raises NotImplementedError' do
      expect { adapter.start_scan }.to raise_error(NotImplementedError)
    end
  end

  describe '#stop_scan' do
    it 'raises NotImplementedError' do
      expect { adapter.stop_scan }.to raise_error(NotImplementedError)
    end
  end

  describe '#connect' do
    it 'raises NotImplementedError' do
      expect { adapter.connect('AA:BB:CC:DD:EE:FF') }.to raise_error(NotImplementedError)
    end
  end

  describe '#disconnect' do
    it 'raises NotImplementedError' do
      expect { adapter.disconnect('AA:BB:CC:DD:EE:FF') }.to raise_error(NotImplementedError)
    end
  end

  describe '#register_disconnection_callback' do
    it 'raises NotImplementedError' do
      callback = proc { :noop }

      expect { adapter.register_disconnection_callback('AA:BB:CC:DD:EE:FF', &callback) }
        .to raise_error(NotImplementedError)
    end
  end

  describe '#unregister_disconnection_callback' do
    it 'raises NotImplementedError' do
      expect { adapter.unregister_disconnection_callback('AA:BB:CC:DD:EE:FF') }.to raise_error(NotImplementedError)
    end
  end

  describe '#discover_services' do
    it 'raises NotImplementedError' do
      expect { adapter.discover_services('AA:BB:CC:DD:EE:FF') }.to raise_error(NotImplementedError)
    end
  end

  describe '#discover_characteristics' do
    it 'raises NotImplementedError' do
      expect { adapter.discover_characteristics('addr', 'svc') }.to raise_error(NotImplementedError)
    end
  end

  describe '#read_characteristic' do
    it 'raises NotImplementedError' do
      expect { adapter.read_characteristic('addr', 'svc', 'char') }.to raise_error(NotImplementedError)
    end
  end

  describe '#discover_included_services' do
    it 'raises NotImplementedError' do
      expect { adapter.discover_included_services('addr', 'svc') }.to raise_error(NotImplementedError)
    end
  end

  describe '#write_characteristic' do
    it 'raises NotImplementedError' do
      expect { adapter.write_characteristic('addr', 'svc', 'char', 'data') }.to raise_error(NotImplementedError)
    end
  end

  describe '#subscribe_characteristic' do
    it 'raises NotImplementedError' do
      expect { adapter.subscribe_characteristic('addr', 'svc', 'char') {} }.to raise_error(NotImplementedError) # rubocop:disable Lint/EmptyBlock
    end
  end

  describe '#unsubscribe_characteristic' do
    it 'raises NotImplementedError' do
      expect { adapter.unsubscribe_characteristic('addr', 'svc', 'char') }.to raise_error(NotImplementedError)
    end
  end

  describe '#discover_descriptors' do
    it 'raises NotImplementedError' do
      expect { adapter.discover_descriptors('addr', 'svc', 'char') }.to raise_error(NotImplementedError)
    end
  end

  describe '#read_descriptor' do
    it 'raises NotImplementedError' do
      expect { adapter.read_descriptor('addr', 'svc', 'char', 'desc') }.to raise_error(NotImplementedError)
    end
  end

  describe '#write_descriptor' do
    it 'raises NotImplementedError' do
      expect { adapter.write_descriptor('addr', 'svc', 'char', 'desc', 'data') }.to raise_error(NotImplementedError)
    end
  end
end
