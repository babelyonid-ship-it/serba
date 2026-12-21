# frozen_string_literal: true

module Ai
  class FlowSchedule < ApplicationRecord
    extend ::Gitlab::Utils::Override
    include CronSchedulable
    include Limitable

    self.table_name = :ai_flow_schedules
    self.limit_name = 'ai_flow_schedules'
    self.limit_scope = :project

    MAX_CONSECUTIVE_FAILURES = 3
    MAX_CONSECUTIVE_SKIPS = 3

    LAST_RUN_ERROR_LIMIT = 1024

    belongs_to :project, optional: false
    belongs_to :flow_trigger, class_name: 'Ai::FlowTrigger',
      foreign_key: :ai_flow_trigger_id, inverse_of: :flow_schedules, optional: false

    validates :cron, cron: true, presence: true, length: { maximum: 255 }
    validates :cron_timezone, cron_timezone: true, presence: true, length: { maximum: 255 }
    validates :description, presence: true, length: { maximum: 255 }

    validate :flow_trigger_project_matches, if: :flow_trigger
    validate :flow_trigger_runs_on_a_schedule, on: :create, if: :flow_trigger

    before_save :reset_consecutive_counts, if: -> { active_changed?(from: false, to: true) }

    enum :last_run_status, { success: 0, sa_invalid: 1, execution_error: 2, skipped: 3 }, prefix: :last_run

    scope :active, -> { where(active: true) }
    scope :preload_project_route, -> { preload(project: :route) }
    scope :preload_project_route_and_organization, -> { preload(project: [:route, :organization]) }
    scope :with_unsuccessful_last_run, -> do
      where.not(last_run_status: [nil, :success]).where.not(last_run_at: nil)
    end
    scope :unsuccessful_for_flow_triggers, ->(flow_triggers) do
      where(flow_trigger: flow_triggers).with_unsuccessful_last_run
    end

    delegate :service_account, to: :flow_trigger

    def worker_cron_expression
      Gitlab::SidekiqConfig.cron_jobs['ai_flow_schedule_worker']['cron']
    end

    # Guards Schedulable's `before_save :set_next_run_at` so that run-state saves
    # (record_success!/record_failure!) don't recalculate next_run_at and silently
    # push the next run forward. Only cron, timezone, or reactivation changes may.
    override :allow_next_run_at_update?
    def allow_next_run_at_update?
      cron_changed? || cron_timezone_changed? || active_changed?(from: false, to: true)
    end

    # Explicitly calculate next_run_at before saving, matching
    # Ci::PipelineSchedule#schedule_next_run! -- the before_save callback
    # won't fire when allow_next_run_at_update? is false (no cron/tz/activation change).
    override :schedule_next_run!
    def schedule_next_run!
      set_next_run_at unless allow_next_run_at_update?

      super
    end

    def record_success!
      update!(
        consecutive_failure_count: 0,
        consecutive_skip_count: 0,
        last_run_status: :success,
        last_run_error: nil,
        last_run_at: Time.current
      )
    end

    def record_skip!(reason_message)
      new_count = consecutive_skip_count + 1

      record_unsuccessful_run!(
        { consecutive_skip_count: new_count, last_run_status: :skipped, last_run_error: reason_message },
        deactivate: new_count >= MAX_CONSECUTIVE_SKIPS,
        audit_message: "Deactivated flow trigger after #{MAX_CONSECUTIVE_SKIPS} consecutive skipped runs " \
          "of its schedule"
      )
    end

    def record_failure!(error_message, status: :execution_error)
      new_count = consecutive_failure_count + 1

      record_unsuccessful_run!(
        { consecutive_failure_count: new_count, last_run_status: status, last_run_error: error_message },
        deactivate: new_count >= MAX_CONSECUTIVE_FAILURES,
        audit_message: "Deactivated flow trigger after #{MAX_CONSECUTIVE_FAILURES} consecutive failures of its schedule"
      )
    end

    def deactivated_by_failures?
      !active? && consecutive_failure_count >= MAX_CONSECUTIVE_FAILURES
    end

    def deactivated_by_skips?
      !active? && consecutive_skip_count >= MAX_CONSECUTIVE_SKIPS
    end

    def deactivated_automatically?
      deactivated_by_failures? || deactivated_by_skips?
    end

    def deactivate!
      update!(active: false, consecutive_failure_count: 0, consecutive_skip_count: 0)
    end

    private

    def record_unsuccessful_run!(attrs, deactivate:, audit_message:)
      attrs = attrs.merge(last_run_error: attrs[:last_run_error]&.truncate(LAST_RUN_ERROR_LIMIT),
        last_run_at: Time.current)
      attrs[:active] = false if deactivate

      transaction do
        update!(attrs)
        # Bypasses FlowTriggers::UpdateService and validations on purpose: a trigger that no longer passes
        # validation (for example supported_events) must still turn off. audit_flow_trigger_deactivation audits it.
        flow_trigger.update_columns(active: false, updated_at: Time.current) if deactivate
      end

      audit_flow_trigger_deactivation(audit_message) if deactivate
    end

    def audit_flow_trigger_deactivation(message)
      ::Gitlab::Audit::Auditor.audit(
        name: 'flow_trigger_updated',
        author: ::Gitlab::Audit::UnauthenticatedAuthor.new(name: '(System)'),
        scope: flow_trigger.container,
        target: flow_trigger,
        target_details: "#{flow_trigger.description} (ID: #{flow_trigger.id})",
        message: message,
        additional_details: { active: { from: true, to: false } }
      )
    rescue StandardError => e
      Gitlab::ErrorTracking.track_exception(e, schedule_id: id, flow_trigger_id: ai_flow_trigger_id)
    end

    def reset_consecutive_counts
      self.consecutive_failure_count = 0
      self.consecutive_skip_count = 0
    end

    def flow_trigger_project_matches
      return if flow_trigger.project_id == project_id

      errors.add(:base, 'flow_trigger project does not match project')
    end

    def flow_trigger_runs_on_a_schedule
      return if flow_trigger.scheduled?

      errors.add(:base, 'flow_trigger does not run on a schedule')
    end
  end
end
