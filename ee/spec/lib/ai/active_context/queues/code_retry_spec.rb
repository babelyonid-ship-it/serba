# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ActiveContext::Queues::CodeRetry, feature_category: :semantic_code_search do
  before do
    allow(::ActiveContext).to receive_message_chain(:adapter, :full_collection_name)
      .and_return(ActiveContextHelpers.code_collection_name)
  end

  describe 'inheritance' do
    it 'inherits from the retry queue' do
      expect(described_class).to be < ::ActiveContext::RetryQueue
    end
  end

  describe '.queue_name' do
    it 'is code_retry' do
      expect(described_class.queue_name).to eq('code_retry')
    end
  end

  describe '.processing_delay' do
    it 'is the retry queue delay' do
      expect(described_class.processing_delay).to eq(::ActiveContext::RetryQueue::PROCESSING_DELAY)
    end
  end

  describe '.failure_queue' do
    it 'is the second retry queue' do
      expect(described_class.failure_queue).to eq(::ActiveContext::SecondRetryQueue)
    end
  end

  describe '.infinite_retry_queue' do
    it 'is the code retry queue' do
      expect(described_class.infinite_retry_queue).to eq(described_class)
    end
  end

  describe '.number_of_shards' do
    before do
      allow(Ai::ActiveContext::Queues::Code).to receive(:limit_throughput?).and_return(false)
    end

    it 'defaults to 1' do
      expect(described_class.number_of_shards).to eq(1)
    end

    context 'when a Code collection record exists' do
      let_it_be_with_reload(:collection) { create(:ai_active_context_collection, :code_collection) }

      it 'defaults to 1' do
        expect(described_class.number_of_shards).to eq(1)
      end

      context 'when retry_queue_shard_count is set' do
        before do
          collection.update_options!(queue_shard_count: 4, retry_queue_shard_count: 3)
        end

        it 'returns the retry_queue_shard_count' do
          expect(described_class.number_of_shards).to eq(3)
        end

        context 'when throughput is limited' do
          before do
            allow(Ai::ActiveContext::Queues::Code).to receive(:limit_throughput?).and_return(true)
          end

          it 'forces number_of_shards to 1' do
            expect(described_class.number_of_shards).to eq(1)
          end
        end
      end
    end
  end

  describe '.limit_throughput?' do
    it 'follows the code queue' do
      allow(Ai::ActiveContext::Queues::Code).to receive(:limit_throughput?).and_return(true)

      expect(described_class.limit_throughput?).to be true

      allow(Ai::ActiveContext::Queues::Code).to receive(:limit_throughput?).and_return(false)

      expect(described_class.limit_throughput?).to be false
    end
  end

  describe '.queues' do
    it 'includes the code retry queue' do
      expect(ActiveContext::Queues.queues).to include('ai_activecontext_queues:{code_retry}')
    end
  end
end
