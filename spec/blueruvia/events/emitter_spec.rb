# frozen_string_literal: true

RSpec.describe BlueRuvia::Events::Emitter do
  let(:emitter_class) do
    Class.new do
      include BlueRuvia::Events::Emitter
    end
  end
  let(:emitter) { emitter_class.new }

  describe '#on' do
    it 'registers a listener' do
      called = false
      emitter.on(:test) { called = true }
      emitter.emit(:test)

      expect(called).to be true
    end

    it 'does not register duplicate blocks' do
      count = 0
      block = proc { count += 1 }
      emitter.on(:test, &block)
      emitter.on(:test, &block)
      emitter.emit(:test)

      expect(count).to eq(1)
    end

    it 'returns self for chaining' do
      expect(emitter.on(:test) {}).to eq(emitter) # rubocop:disable Lint/EmptyBlock
    end

    it 'raises ArgumentError without a listener block' do
      expect { emitter.on(:test) }.to raise_error(ArgumentError, /listener block/)
    end
  end

  describe '#off' do
    it 'removes a listener' do
      called = false
      block = proc { called = true }
      emitter.on(:test, &block)
      emitter.off(:test, &block)
      emitter.emit(:test)

      expect(called).to be false
    end

    it 'returns self for chaining' do
      block = proc {}
      expect(emitter.off(:test, &block)).to eq(emitter)
    end

    it 'removes all listeners for the event when no block is given' do
      count = 0
      emitter.on(:test) { count += 1 }
      emitter.on(:test) { count += 1 }

      emitter.off(:test)
      emitter.emit(:test)

      expect(count).to eq(0)
    end
  end

  describe '#once' do
    it 'fires the listener only once' do
      count = 0
      emitter.once(:test) { count += 1 }
      emitter.emit(:test)
      emitter.emit(:test)

      expect(count).to eq(1)
    end

    it 'removes the wrapper listener after the first emission' do
      emitter.once(:test) { nil }

      emitter.emit(:test)

      expect(emitter.send(:event_listeners)[:test]).to be_empty
    end

    it 'raises ArgumentError without a listener block' do
      expect { emitter.once(:test) }.to raise_error(ArgumentError, /listener block/)
    end
  end

  describe '#emit' do
    it 'passes arguments to listeners' do
      received = nil
      emitter.on(:test) { |val| received = val }
      emitter.emit(:test, 42)

      expect(received).to eq(42)
    end

    it 'calls listeners in registration order' do
      order = []
      emitter.on(:test) { order << :first }
      emitter.on(:test) { order << :second }
      emitter.emit(:test)

      expect(order).to eq(%i[first second])
    end

    it 'logs errors from listeners without stopping' do
      logger = instance_double(Logger)
      allow(logger).to receive(:error)
      BlueRuvia.configure { |c| c.logger = logger }

      emitter.on(:test) { raise 'boom' }
      called = false
      emitter.on(:test) { called = true }
      emitter.emit(:test)

      expect(called).to be true
      expect(logger).to have_received(:error).with(/boom/)
    end

    it 'does nothing for events with no listeners' do
      expect { emitter.emit(:nonexistent) }.not_to raise_error
    end
  end
end
