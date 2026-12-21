# frozen_string_literal: true

module Authn
  module DataRetention
    class IamOutboxCleanupWorker
      include ApplicationWorker
      include CronjobQueue # rubocop:disable Scalability/CronWorkerContext -- does not perform work scoped to a context

      idempotent!
      deduplicate :until_executing, including_scheduled: true
      data_consistency :sticky
      feature_category :system_access
      concurrency_limit -> { 1 }
      defer_on_database_health_signal :gitlab_main, [:iam_outbox], 5.minutes

      REQUEUE_DELAY = 3.minutes

      def perform(cursor = nil)
        return unless Gitlab::CurrentSettings.authn_data_retention_cleanup_enabled?

        result = IamOutboxCleanupService.new(cursor: cursor).execute
        next_cursor = result.payload[:cursor]

        self.class.perform_in(REQUEUE_DELAY, next_cursor) if next_cursor

        log_extra_metadata_on_done(:result, result.payload)
      end
    end
  end
end
