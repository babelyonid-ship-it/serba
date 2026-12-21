# frozen_string_literal: true

module Ai
  module ActiveContext
    module Queues
      class CodeRetry < ::ActiveContext::RetryQueue
        COLLECTION_CLASS = ::Ai::ActiveContext::Collections::Code

        DEFAULT_SHARD_COUNT = 1

        class << self
          def number_of_shards
            return DEFAULT_SHARD_COUNT if limit_throughput?

            COLLECTION_CLASS.collection_record&.retry_queue_shard_count || DEFAULT_SHARD_COUNT
          end

          def limit_throughput?
            Code.limit_throughput?
          end

          def infinite_retry_queue
            self
          end
        end
      end
    end
  end
end
