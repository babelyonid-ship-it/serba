# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ActiveContext::UpdateQueueShardCountService, feature_category: :semantic_code_search do
  describe '#execute' do
    before do
      allow(::ActiveContext::Config).to receive(:logger).and_return(logger)
    end

    let(:logger) { instance_double(::Gitlab::ActiveContext::Logger, info: nil) }

    let(:collection_class) { ::Ai::ActiveContext::Collections::Code }
    let(:queue_class) { collection_class.queue }
    let(:option_key) { :queue_shard_count }
    let(:shard_count) { 2 }

    let_it_be(:connection) { create(:ai_active_context_connection, :elasticsearch) }
    let_it_be_with_reload(:collection_record) do
      create(:ai_active_context_collection, :code_collection, connection: connection)
    end

    subject(:execute) do
      described_class.new(
        collection_class: collection_class,
        queue_class: queue_class,
        shard_count: shard_count
      ).execute
    end

    context 'when ActiveContext indexing is disabled' do
      it 'returns an error response' do
        allow(::ActiveContext).to receive(:indexing?).and_return(false)

        result = execute
        expect(result).to be_error
        expect(result.message).to eq('indexing is disabled')
      end
    end

    describe 'invalid shard_count values' do
      before do
        allow(::ActiveContext).to receive(:indexing?).and_return(true)
      end

      where(:shard_count) do
        [0, -1, nil, "str"]
      end

      with_them do
        it 'returns an error response' do
          result = execute
          expect(result).to be_error
          expect(result.message).to eq('shard_count must be a positive integer')
        end
      end
    end

    context 'when the queue is not supported' do
      let(:queue_class) { ::ActiveContext::RetryQueue }

      it 'returns an error response' do
        allow(::ActiveContext).to receive(:indexing?).and_return(true)

        result = execute
        expect(result).to be_error
        expect(result.message).to eq('queue_class must be one of: Ai::ActiveContext::Queues::Code, Ai::ActiveContext::Queues::CodeRetry')
      end
    end

    context 'when collection record does not exist' do
      it 'returns an error response' do
        allow(::ActiveContext).to receive(:indexing?).and_return(true)
        allow(collection_class).to receive(:collection_record).and_return(nil)

        result = execute
        expect(result).to be_error
        expect(result.message).to eq('collection_record not found')
      end
    end

    context 'when no queue class is given' do
      subject(:execute) do
        described_class.new(collection_class: collection_class, shard_count: shard_count).execute
      end

      before do
        allow(::ActiveContext).to receive(:indexing?).and_return(true)
        allow(collection_class).to receive(:collection_record).and_return(collection_record)
        allow(collection_class.queue).to receive(:limit_throughput?).and_return(false)
      end

      it 'updates the queue_shard_count of the code queue' do
        expect(execute).to be_success

        expect(collection_record.reload.queue_shard_count).to eq(2)
        expect(collection_record.retry_queue_shard_count).to be_nil
      end
    end

    shared_examples 'updating the shard count' do
      let(:other_option_key) { option_key == :queue_shard_count ? :retry_queue_shard_count : :queue_shard_count }

      context "when the queue's throughput is limited" do
        it 'returns an error response' do
          allow(::ActiveContext).to receive(:indexing?).and_return(true)
          allow(collection_class).to receive(:collection_record).and_return(collection_record)
          allow(queue_class).to receive(:limit_throughput?).and_return(true)

          result = execute
          expect(result).to be_error
          expect(result.message).to eq(
            "this collection's queue throughput is rate limited, " \
              "you cannot update the #{option_key}"
          )
        end
      end

      context 'when there are pending or in-progress ReenqueueOrphanedRefs tasks' do
        it 'returns an error response' do
          allow(::ActiveContext).to receive(:indexing?).and_return(true)
          allow(collection_class).to receive(:collection_record).and_return(collection_record)
          allow(queue_class).to receive(:limit_throughput?).and_return(false)

          create(:ai_active_context_task, connection: connection,
            name: ::Ai::ActiveContext::Tasks::ReenqueueOrphanedRefs.name)
          create(:ai_active_context_task, :in_progress, connection: connection,
            name: ::Ai::ActiveContext::Tasks::ReenqueueOrphanedRefs.name)

          result = execute
          expect(result).to be_error
          expect(result.message).to eq('shard rebalancing in progress, please try again later')
        end
      end

      context 'when all pre-requisites are satisfied' do
        before do
          allow(::ActiveContext).to receive(:indexing?).and_return(true)
          allow(collection_class).to receive(:collection_record).and_return(collection_record)
          allow(queue_class).to receive(:limit_throughput?).and_return(false)

          # create ReenqueueOrphanedRefs that are not processable
          inactive_connection = create(:ai_active_context_connection, :inactive)
          create(:ai_active_context_task, :in_progress, connection: inactive_connection,
            name: ::Ai::ActiveContext::Tasks::ReenqueueOrphanedRefs.name)
          create(:ai_active_context_task, :failed, connection: connection,
            name: ::Ai::ActiveContext::Tasks::ReenqueueOrphanedRefs.name)
          create(:ai_active_context_task, :completed, connection: connection,
            name: ::Ai::ActiveContext::Tasks::ReenqueueOrphanedRefs.name)

          allow(::Ai::ActiveContext::TaskService).to receive(:new).and_call_original
          allow(collection_record).to receive(:update_options!).and_call_original
        end

        let(:shard_count) { 2 }

        context 'when the cached collection record is stale' do
          before do
            stale_record = ::Ai::ActiveContext::Collection.find(collection_record.id)
            collection_record.update_options!(option_key => 8, other_option_key => 5)
            allow(collection_class).to receive(:collection_record).and_return(stale_record)
          end

          it 'updates from the stored value and keeps the other shard count' do
            expect { execute }.to change { ::Ai::ActiveContext::Task.count }.by(2)

            expect(collection_record.reload.public_send(option_key)).to eq(2)
            expect(collection_record.public_send(other_option_key)).to eq(5)
          end
        end

        context 'when new shard_count is equal to the previous one' do
          before do
            collection_record.update_options!(option_key => 2)
          end

          it 'does not make any updates' do
            expect(collection_record).not_to receive(:update_options!)
            result = nil

            expect do
              result = execute
            end.not_to change { ::Ai::ActiveContext::Task.count }

            expect(result).to be_success
            expect(result.payload).to eq({
              updated: false,
              message: "The #{option_key} value is the same as the current one."
            })
          end
        end

        context 'when new shard_count is greater than the previous one' do
          before do
            collection_record.update_options!(option_key => 1, other_option_key => 7)
          end

          it 'updates the shard count but does not create tasks' do
            expect(logger).to receive(:info).with({
              "class_name" => 'Ai::ActiveContext::UpdateQueueShardCountService',
              "collection" => "code",
              "message" => "#{option_key} updated",
              "old_value" => 1,
              "new_value" => 2,
              "reenqueued_shards" => []
            })

            result = nil

            expect do
              result = execute
            end.not_to change { ::Ai::ActiveContext::Task.count }

            expect(result).to be_success
            expect(result.payload).to eq({ updated: true, reenqueued_shards: [] })
            expect(collection_record.public_send(option_key)).to eq(2)
            expect(collection_record.public_send(other_option_key)).to eq(7)
          end
        end

        context 'when new shard_count is less than the previous one' do
          before do
            collection_record.update_options!(option_key => 10, other_option_key => 7)
          end

          it 'updates the shard count and creates the expected tasks' do
            expected_reenqueued_shards = [2, 3, 4, 5, 6, 7, 8, 9]

            expect(logger).to receive(:info).with({
              "class_name" => 'Ai::ActiveContext::UpdateQueueShardCountService',
              "message" => "#{option_key} updated",
              "collection" => "code",
              "old_value" => 10,
              "new_value" => 2,
              "reenqueued_shards" => expected_reenqueued_shards
            })

            result = nil

            expect do
              result = execute
            end.to change { ::Ai::ActiveContext::Task.count }.by(2)

            expect(result).to be_success
            expect(result.payload).to eq({
              updated: true,
              reenqueued_shards: expected_reenqueued_shards
            })

            created_tasks = ::Ai::ActiveContext::Task.order(id: :desc).limit(2)
            expect(created_tasks[0].params).to eq(
              { 'collection' => 'code', 'queue_shards' => [7, 8, 9], 'queue' => queue_class.queue_name }
            )
            expect(created_tasks[1].params).to eq(
              { 'collection' => 'code', 'queue_shards' => [2, 3, 4, 5, 6], 'queue' => queue_class.queue_name }
            )

            expect(collection_record.public_send(option_key)).to eq(2)
            expect(collection_record.public_send(other_option_key)).to eq(7)
          end

          context 'when there is an error in task creation' do
            before do
              allow(::Ai::ActiveContext::TaskService).to receive(:new).and_return(task_service)
            end

            let(:task_service) { instance_double(Ai::ActiveContext::TaskService, :create_task) }

            it 'does not update the shard count' do
              allow(task_service).to receive(:create_task).and_raise(StandardError, 'some error')

              expect { execute }.to raise_error(StandardError, 'some error')

              expect(collection_record.reload.public_send(option_key)).to eq(10)
            end
          end
        end
      end
    end

    context 'when the queue is the code queue' do
      let(:queue_class) { ::Ai::ActiveContext::Queues::Code }
      let(:option_key) { :queue_shard_count }

      it_behaves_like 'updating the shard count'
    end

    context 'when the queue is the code retry queue' do
      let(:queue_class) { ::Ai::ActiveContext::Queues::CodeRetry }
      let(:option_key) { :retry_queue_shard_count }

      it_behaves_like 'updating the shard count'
    end
  end
end
