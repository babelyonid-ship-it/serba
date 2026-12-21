# frozen_string_literal: true

module Ai
  module ActiveContext
    class UpdateQueueShardCountService
      include Gitlab::Utils::StrongMemoize
      include Ai::ActiveContext::Concerns::Loggable

      SHARD_BATCH_SIZE_FOR_REENQUEUE = 5

      OPTION_KEYS = {
        'code' => :queue_shard_count,
        'code_retry' => :retry_queue_shard_count
      }.freeze

      def initialize(collection_class:, shard_count:, queue_class: nil)
        @collection_class = collection_class
        @queue_class = queue_class || collection_class.queue
        @shard_count = shard_count.to_i
      end

      def execute
        valid, error = validate_prerequisites
        return ServiceResponse.error(message: error) unless valid

        collection_record.with_lock { apply_shard_count }
      end

      private

      attr_reader :collection_class, :queue_class, :shard_count

      def apply_shard_count
        previous_shard_count = stored_shard_count

        if shard_count == previous_shard_count
          return ServiceResponse.success(
            payload: {
              updated: false,
              message: "The #{option_key} value is the same as the current one."
            }
          )
        end

        reenqueued_shards = update_queue_shard_count(previous_shard_count)
        ServiceResponse.success(payload: { updated: true, reenqueued_shards: reenqueued_shards })
      end

      def validate_prerequisites
        return [false, "indexing is disabled"] unless ::ActiveContext.indexing?

        unless allowed_queue_classes.include?(queue_class)
          return [false, "queue_class must be one of: #{allowed_queue_classes.join(', ')}"]
        end

        return [false, "shard_count must be a positive integer"] unless shard_count > 0
        return [false, "collection_record not found"] if collection_record.blank?

        if queue_class.limit_throughput?
          return [
            false,
            "this collection's queue throughput is rate limited, " \
              "you cannot update the #{option_key}"
          ]
        end

        if reenqueue_orphaned_refs_tasks_present?
          return [false, "shard rebalancing in progress, please try again later"]
        end

        [true, nil]
      end

      def reenqueue_orphaned_refs_tasks_present?
        ::Ai::ActiveContext::Task.with_active_connection.pending_or_in_progress.by_name(
          ::Ai::ActiveContext::Tasks::ReenqueueOrphanedRefs.name
        ).exists?
      end

      def update_queue_shard_count(previous_shard_count)
        collection_record.update_options!(option_key => shard_count)

        # If the new shard count is greater than the previous one
        # there will be no orphaned queues
        if shard_count > previous_shard_count
          log_queue_shard_count_update(previous_shard_count)
          return []
        end

        reenqueued_shards = create_reenqueue_orphaned_refs_tasks(previous_shard_count)
        log_queue_shard_count_update(previous_shard_count, reenqueued_shards)

        reenqueued_shards
      end

      def create_reenqueue_orphaned_refs_tasks(previous_shard_count)
        reenqueued_shards = []

        orphaned_shards = (shard_count...previous_shard_count).to_a
        orphaned_shards.each_slice(SHARD_BATCH_SIZE_FOR_REENQUEUE) do |sliced_shards|
          TaskService.new.create_task(
            ::Ai::ActiveContext::Tasks::ReenqueueOrphanedRefs,
            params: orphaned_queue_task_params(sliced_shards)
          )

          reenqueued_shards += sliced_shards
        end

        reenqueued_shards
      end

      def orphaned_queue_task_params(shards)
        { 'collection' => collection_name, 'queue_shards' => shards, 'queue' => queue_class.queue_name }
      end

      def allowed_queue_classes
        collection_class.shard_count_queue_classes
      end

      def option_key
        OPTION_KEYS.fetch(queue_class.queue_name)
      end

      def stored_shard_count
        queue_class.number_of_shards
      end

      def collection_record
        collection_class.collection_record
      end
      strong_memoize_attr :collection_record

      def collection_name
        collection_record.name_without_prefix
      end
      strong_memoize_attr :collection_name

      def log_queue_shard_count_update(previous_count, reenqueued_shards = [])
        logger.info(
          build_structured_payload(
            message: "#{option_key} updated",
            collection: collection_name,
            old_value: previous_count,
            new_value: shard_count,
            reenqueued_shards: reenqueued_shards
          )
        )
      end
    end
  end
end
