# frozen_string_literal: true

module Ai
  class RunFlowScheduleWorker
    include ApplicationWorker
    include Gitlab::InternalEventsTracking

    data_consistency :sticky

    sidekiq_options retry: true
    feature_category :dap_triggers
    deduplicate :until_executed, including_scheduled: true
    idempotent!

    concurrency_limit -> { 100 }

    UNEXPECTED_ERROR_MESSAGE = 'Flow execution failed unexpectedly'

    SKIPPED_RUN_REASONS = %i[
      flow_disabled_by_feature_flag
      non_human_trigger_not_permitted
      usage_quota_exceeded
      instance_concurrent_session_limit
    ].freeze

    OUTCOME_MESSAGES = {
      succeeded: 'Scheduled flow run dispatched',
      skipped: 'Scheduled flow run skipped',
      failed: 'Scheduled flow run failed'
    }.freeze

    ERROR_MESSAGE_LIMIT = 1024

    def perform(schedule_id, options = {})
      schedule = ::Ai::FlowSchedule.find_by_id(schedule_id)

      error = validation_error(schedule, options)
      return record_skipped(schedule, error.reason, error.message, schedule_id: schedule_id) if error

      advance_next_run_at!(schedule) if options['scheduling']

      execute_flow(schedule)
    end

    private

    def validation_error(schedule, options)
      return skip_response('Schedule not found', :schedule_not_found) unless schedule

      return skip_response('Schedule is not active, skipping scheduled run', :schedule_inactive) unless schedule.active?

      return skip_response('Flow trigger not found for schedule', :flow_trigger_not_found) unless schedule.flow_trigger

      project = schedule.project
      return skip_response('Project not found for schedule', :project_not_found) unless project

      unless Feature.enabled?(:ai_flow_schedules, project)
        return skip_response('Flow schedules are not enabled for this project, skipping scheduled run',
          :schedules_feature_flag_disabled)
      end

      if options['scheduling'] && schedule.next_run_at&.future?
        return skip_response('Schedule next run time is in future', :next_run_in_future)
      end

      nil
    end

    def skip_response(message, reason)
      ServiceResponse.error(message: message, reason: reason)
    end

    # @note Runs after next_run_at advances, so resuming skips missed runs and each counted skip is one
    #   missed occurrence, not one dispatcher tick. Ahead of schedulable_target?: a paused or
    #   disabled trigger must skip quietly regardless of other issues.
    def quiet_skip(flow_trigger, project)
      unless flow_trigger.active?
        return skip_response('Flow trigger is not active, skipping scheduled run', :trigger_inactive)
      end

      unless flow_trigger.scheduled?
        return skip_response('Flow trigger no longer runs on a schedule, skipping scheduled run',
          :trigger_not_scheduled)
      end

      if project.self_or_ancestors_archived?
        return skip_response('Project or ancestors are archived', :project_archived)
      end

      if project.deletion_in_progress_or_scheduled_in_hierarchy_chain?
        return skip_response('Project, namespace or ancestors are scheduled for deletion',
          :project_pending_deletion)
      end

      unless flow_trigger.scheduled_triggers_beta_available?(project)
        return skip_response('Scheduled automations require experiment and beta features, skipping scheduled run',
          :beta_features_unavailable)
      end

      unless project.duo_scheduled_triggers_enabled
        return skip_response('Scheduled automations are turned off, skipping scheduled run',
          :scheduled_automations_disabled)
      end

      unless project.duo_remote_flows_enabled
        return skip_response('Flow execution is turned off, skipping scheduled run', :flow_execution_disabled)
      end

      nil
    end

    def advance_next_run_at!(schedule)
      # Advance next_run_at BEFORE execution to prevent duplicate runs
      # if the worker is retried or the cron fires again while executing.
      schedule.schedule_next_run!
    end

    def execute_flow(schedule)
      flow_trigger = schedule.flow_trigger
      project = schedule.project

      skip = quiet_skip(flow_trigger, project)
      return record_skipped(schedule, skip.reason, skip.message) if skip

      unless flow_trigger.schedulable_target?
        return handle_failure(schedule, ::Ai::FlowTrigger.unsupported_schedule_target_message,
          reason: :unsupported_target)
      end

      response = ::Ai::FlowTriggers::RunService.new(
        project: project,
        flow_trigger: flow_trigger,
        trigger_source: :scheduled,
        flow_schedule: schedule
      ).execute({ event: :scheduled })

      # RunService returns [response, workflow] or just response
      response, _workflow = response if response.is_a?(Array)

      workflow_id = workflow_id_from(response)

      if response&.success?
        was_skipped = schedule.last_run_skipped?
        schedule.record_success!
        end_quota_outage(schedule) if was_skipped
        record_outcome(:succeeded, schedule, workflow_id: workflow_id)
      elsif skipped_run?(response)
        record_skipped(schedule, response.reason, "#{join_message(response.message)}, skipping scheduled run",
          workflow_id: workflow_id)
      else
        handle_failure(schedule, failure_message(response), reason: response&.reason || :run_service_error,
          workflow_id: workflow_id)
      end
    rescue StandardError => e
      track_error(schedule, e)
      handle_failure(schedule, UNEXPECTED_ERROR_MESSAGE, reason: :unexpected_error)
    end

    def failure_message(response)
      return ::Ai::FlowTrigger.mixed_event_types_message if
        response&.reason == :autonomous_trigger_source_not_permitted

      response&.message || 'Unknown execution error'
    end

    def skipped_run?(response)
      response.present? && SKIPPED_RUN_REASONS.include?(response.reason)
    end

    def join_message(message)
      message.is_a?(String) ? message : Array(message).join(', ')
    end

    def handle_failure(schedule, error_message, reason:, workflow_id: nil)
      error_message = join_message(error_message)
      schedule.record_failure!(error_message)

      deactivated = schedule.deactivated_by_failures?

      record_outcome(:failed, schedule,
        reason: reason,
        error_message: error_message,
        workflow_id: workflow_id,
        consecutive_failure_count: schedule.consecutive_failure_count,
        deactivated: deactivated)

      NotificationService.new.ai_flow_schedule_deactivated(schedule) if deactivated
    end

    def record_skipped(schedule, reason, message, schedule_id: nil, **extra)
      reason_message = user_facing_skip_reason(reason)
      recorded = schedule && reason_message && record_skip_on(schedule, reason_message)
      notify_quota_exhausted(schedule) if schedule && reason == :usage_quota_exceeded

      deactivated = recorded && schedule.deactivated_by_skips?
      skip_fields = {}
      skip_fields = { consecutive_skip_count: schedule.consecutive_skip_count, deactivated: deactivated } if recorded

      record_outcome(:skipped, schedule,
        reason: reason, error_message: message, schedule_id: schedule_id, **extra, **skip_fields)

      notify_deactivated(schedule) if deactivated
    end

    def notify_deactivated(schedule)
      NotificationService.new.ai_flow_schedule_deactivated(schedule, cause: :skips)
    rescue StandardError => e
      track_error(schedule, e)
    end

    def notify_quota_exhausted(schedule)
      ::Ai::FlowSchedules::QuotaExhaustedNotificationService.new(project: schedule.project).notify
    rescue StandardError => e
      track_error(schedule, e)
    end

    def end_quota_outage(schedule)
      ::Ai::FlowSchedules::QuotaExhaustedNotificationService.new(project: schedule.project).outage_ended
    rescue StandardError => e
      track_error(schedule, e)
    end

    # @note The caller must not report a deactivation that did not happen.
    def record_skip_on(schedule, reason_message)
      schedule.record_skip!(reason_message)
      true
    rescue StandardError => e
      track_error(schedule, e)
      false
    end

    # @note Only reasons a user can act on are surfaced in the schedule's last-run slot, and only those
    #   count toward deactivating it. Reasons that explain nothing useful stay log only.
    def user_facing_skip_reason(reason)
      case reason
      when :project_archived
        s_('AiFlowSchedules|The project or one of its parent groups is archived.')
      when :project_pending_deletion
        s_('AiFlowSchedules|The project or one of its parent groups is scheduled for deletion.')
      when :usage_quota_exceeded
        s_('AiFlowSchedules|No GitLab Credits remain for this billing period.')
      when :beta_features_unavailable
        s_('AiFlowSchedules|Experiment and beta features are turned off for the instance or group.')
      when :scheduled_automations_disabled
        s_('AiFlowSchedules|Scheduled automations are turned off for this project.')
      when :flow_execution_disabled
        s_('AiFlowSchedules|Flow execution is turned off for this project.')
      end
    end

    def record_outcome(outcome, schedule, reason: nil, error_message: nil, schedule_id: nil, workflow_id: nil, **extra)
      project = schedule&.project

      payload = build_structured_payload_labkit(
        ::Labkit::Fields::LOG_MESSAGE => OUTCOME_MESSAGES.fetch(outcome),
        outcome: outcome.to_s,
        outcome_reason: reason&.to_s,
        trigger_source: 'scheduled',
        flow_schedule_id: schedule&.id || schedule_id,
        flow_trigger_id: schedule&.ai_flow_trigger_id,
        ::Labkit::Fields::ERROR_MESSAGE => error_message&.truncate(ERROR_MESSAGE_LIMIT),
        ::Labkit::Fields::GL_PROJECT_ID => project&.id,
        ::Labkit::Fields::GL_ROOT_NAMESPACE_ID => project&.namespace&.traversal_ids&.first,
        ::Labkit::Fields::DUO_WORKFLOW_ID => workflow_id,
        **extra
      ).compact

      if outcome == :failed
        Gitlab::AppLogger.error(payload)
      else
        Gitlab::AppLogger.info(payload)
      end

      track_internal_event(
        'dispatch_ai_flow_schedule_run',
        project: project,
        additional_properties: { label: outcome.to_s, property: reason&.to_s }.compact
      )
    end

    def workflow_id_from(response)
      payload = response&.payload
      return unless payload.is_a?(Hash)

      payload[:workflow]&.id
    end

    def track_error(schedule, error)
      Gitlab::ErrorTracking.track_exception(
        error,
        schedule_id: schedule.id,
        flow_trigger_id: schedule.ai_flow_trigger_id
      )
    end
  end
end
