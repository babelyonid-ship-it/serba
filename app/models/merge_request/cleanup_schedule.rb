# frozen_string_literal: true

class MergeRequest::CleanupSchedule < ApplicationRecord
  STATUSES = {
    unstarted: 0,
    running: 1,
    completed: 2,
    failed: 3
  }.freeze

  FAILURE_THRESHOLD = 3
  MAX_FAILURE_THRESHOLD = 10

  # NOTE: Limit the number of stuck schedule jobs to retry just in case it becomes too big.
  STUCK_RETRY_LIMIT = 5
  # NOTE: Same idea as STUCK_RETRY_LIMIT, applied to the periodic retry of failed schedules.
  FAILED_RETRY_LIMIT = 5
  FAILED_RETRY_INTERVAL = 7.days
  # A schedule reaches failed after MAX_FAILURE_THRESHOLD + 1 (11) in-worker attempts with backoff.
  # The weekly budget mirrors it so that stays the only knob, and a finite budget is what keeps the
  # hourly retryable_failed scan bounded. 11 weeks is a consequence of that, not a tuned target.
  ABANDON_THRESHOLD = (MAX_FAILURE_THRESHOLD + 1) * 2

  belongs_to :merge_request, inverse_of: :cleanup_schedule

  validates :scheduled_at, presence: true

  state_machine :status, initial: :unstarted do
    state :unstarted, value: STATUSES[:unstarted]
    state :running, value: STATUSES[:running]
    state :completed, value: STATUSES[:completed]
    state :failed, value: STATUSES[:failed]

    event :run do
      transition unstarted: :running
    end

    event :retry do
      transition running: :unstarted
    end

    event :retry_later do
      transition running: :unstarted
    end

    event :complete do
      transition running: :completed
    end

    event :mark_as_failed do
      transition running: :failed
    end

    event :retry_failed do
      transition failed: :unstarted
    end

    before_transition to: [:completed] do |cleanup_schedule, _transition|
      cleanup_schedule.completed_at = Time.current
    end

    # Must run before the failed_count increment below, so the delay is based on the failures so far.
    before_transition on: :retry_later do |cleanup_schedule, _transition|
      cleanup_schedule.scheduled_at = cleanup_schedule.failed_count.hours.from_now
    end

    # failed_count is not reset: it is a lifetime counter that bounds the weekly retries.
    before_transition on: :retry_failed do |cleanup_schedule, _transition|
      cleanup_schedule.scheduled_at = Time.current
    end

    before_transition from: :running, to: [:unstarted, :failed] do |cleanup_schedule, _transition|
      cleanup_schedule.failed_count += 1
    end
  end

  scope :scheduled_and_unstarted, -> {
    where('completed_at IS NULL AND scheduled_at <= NOW() AND status = ?', STATUSES[:unstarted])
      .order('scheduled_at DESC')
  }

  # NOTE: It is considered stuck as it is unusual to take more than 6 hours to finish the cleanup task.
  scope :stuck, -> {
    where('updated_at <= NOW() - interval \'6 hours\' AND status = ?', STATUSES[:running])
  }

  scope :retryable_failed, -> {
    where(
      'updated_at <= ? AND failed_count < ? AND status = ?',
      FAILED_RETRY_INTERVAL.ago, ABANDON_THRESHOLD, STATUSES[:failed]
    )
  }

  def self.start_next
    MergeRequest::CleanupSchedule.transaction do
      cleanup_schedule = scheduled_and_unstarted.lock('FOR UPDATE SKIP LOCKED').first

      next if cleanup_schedule.blank?

      cleanup_schedule.run!
      cleanup_schedule
    end
  end

  def self.stuck_retry!
    stuck.limit(STUCK_RETRY_LIMIT).map(&:retry!)
  end

  def self.failed_retry!
    retryable_failed.limit(FAILED_RETRY_LIMIT).map(&:retry_failed!)
  end
end
