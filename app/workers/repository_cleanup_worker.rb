# frozen_string_literal: true

class RepositoryCleanupWorker # rubocop:disable Scalability/IdempotentWorker
  include ApplicationWorker
  include Sidekiq::InterruptionsExhausted

  MAX_INTERRUPTIONS_ERROR_MESSAGE = 'The cleanup job was interrupted too many times and could not complete. ' \
    'Please try again.'

  # Below the 300 s execution target of `urgency :throttled`, so that a run which stops at the cap still ends
  # within it. The margin covers the batch in flight (up to 25 diffs, each deleting an external file, or 1000 note
  # diff files), a slice lookup and the hand-off; if the object storage is slow, a long batch can still overrun it.
  RUNTIME_MARGIN_S = 20

  data_consistency :always

  sidekiq_options retry: 3, max_retries_after_interruption: 10
  feature_category :repository_services
  urgency :throttled

  sidekiq_retries_exhausted do |msg, _err|
    new.perform_failure(*msg['args'], msg['error_message'])
  end

  sidekiq_interruptions_exhausted do |job|
    new.perform_failure(*job['args'], MAX_INTERRUPTIONS_ERROR_MESSAGE)
  end

  def perform(project_id, user_id)
    project = Project.find(project_id)
    user = User.find(user_id)

    service = Projects::CleanupService.new(project, user, stop_requested: stop_requested(project))
    completed = service.execute

    log_extra_metadata_on_done(:merge_request_diffs_deleted, service.stats[:merge_request_diffs])
    log_extra_metadata_on_done(:note_diff_files_deleted, service.stats[:note_diff_files])

    if completed
      notification_service.repository_cleanup_success(project, user)
    else
      hand_off(project_id, user_id)
    end
  end

  def perform_failure(project_id, user_id, error)
    project = Project.find_by_id(project_id)
    return unless project

    project.set_repository_writable!
    remove_bfg_object_map(project)

    user = User.find_by_id(user_id)
    return unless user

    notification_service.repository_cleanup_failure(project, user, error)
  end

  private

  def stop_requested(project)
    return unless Feature.enabled?(:repository_cleanup_hand_off, project)

    runtime_limiter = Gitlab::Metrics::RuntimeLimiter.new(max_runtime)

    -> { interrupted? || runtime_limiter.over_time? }
  end

  # @note A new job carries on where this one stopped, so the stop does not count towards
  #   `max_retries_after_interruption`.
  def hand_off(project_id, user_id)
    log_extra_metadata_on_done(:handed_off_reason, interrupted? ? 'shutdown' : 'runtime_limit')

    self.class.perform_async(project_id, user_id)
  end

  def max_runtime
    Gitlab::Metrics::SidekiqSlis.execution_duration_for_urgency(self.class.get_urgency.to_s) - RUNTIME_MARGIN_S
  end

  def remove_bfg_object_map(project)
    project.bfg_object_map.remove!
  rescue StandardError => e
    # Don't let a failed map removal skip the failure notification.
    Gitlab::ErrorTracking.track_exception(e, project_id: project.id)
  end

  def notification_service
    @notification_service ||= NotificationService.new
  end
end
