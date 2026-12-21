# frozen_string_literal: true

class ScheduleMergeRequestCleanupRefsWorker
  include ApplicationWorker

  data_consistency :always

  include CronjobQueue # rubocop:disable Scalability/CronWorkerContext

  feature_category :code_review_workflow
  idempotent!

  def perform
    return if Gitlab::Database.read_only?

    MergeRequest::CleanupSchedule.stuck_retry!

    retried = MergeRequest::CleanupSchedule.failed_retry!
    log_extra_metadata_on_done(:failed_retried_count, retried.size)

    MergeRequestCleanupRefsWorker.perform_with_capacity
  end
end
