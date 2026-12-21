# frozen_string_literal: true

module Authn
  module DataRetention
    # Deletes `iam_outbox` rows that were delivered to L0 and are older than the retention period.
    class IamOutboxCleanupService
      MAX_RUNTIME = 3.minutes
      ITERATION_DELAY = 0.1
      BATCH_SIZE = 10_000
      SUB_BATCH_SIZE = 1_000

      def initialize(cursor: nil)
        @cursor = cursor.to_i
        @cutoff_date = Authn::IamOutbox::RETENTION_PERIOD.ago.beginning_of_day
      end

      def execute
        runtime_limiter = Gitlab::Metrics::RuntimeLimiter.new(MAX_RUNTIME)
        total_deleted = 0
        next_cursor = nil

        # rubocop: disable CodeReuse/ActiveRecord -- No index on created_at; filters stay inside primary key ranges.
        Authn::IamOutbox.where('id > ?', cursor).each_batch(of: BATCH_SIZE) do |batch|
          # Read before the deletes: a fully deleted batch has no last row.
          last_id, last_created_at = batch.reorder(id: :desc).pick(:id, :created_at)

          batch.each_batch(of: SUB_BATCH_SIZE) do |sub_batch|
            count = sub_batch.where.not(l0_delivered_at: nil).where(created_at: ..cutoff_date).delete_all
            # rubocop: enable CodeReuse/ActiveRecord
            next if count == 0

            log_sub_batch_deleted(count)

            total_deleted += count

            sleep ITERATION_DELAY
          end

          # created_at grows with id, so later batches hold no old rows.
          break if last_created_at > cutoff_date

          if runtime_limiter.over_time?
            next_cursor = last_id
            break
          end
        end

        ServiceResponse.success(payload: {
          total_deleted: total_deleted,
          over_time: runtime_limiter.was_over_time?,
          cutoff_date: cutoff_date,
          cursor: next_cursor
        })
      end

      private

      attr_reader :cursor, :cutoff_date

      def log_sub_batch_deleted(count)
        Gitlab::AppLogger.info(
          Labkit::Fields::CLASS_NAME => self.class.name,
          Labkit::Fields::LOG_MESSAGE => 'Deleted IAM outbox sub-batch',
          sub_batch_deleted: count,
          cutoff_date: cutoff_date
        )
      end
    end
  end
end
