# frozen_string_literal: true

module Ai
  module DuoWorkflows
    # Refuses a session once the instance has too many concurrent DAP sessions.
    #
    # @note Soft cap: two sessions racing at the limit can both pass. The limit protects capacity, so a small
    #   overshoot is fine, while an alternative lock could make every session wait behind a slow count.
    class CheckSessionLimitService
      include ::Gitlab::Loggable

      ACTIVITY_WINDOW = 1.hour
      CHECKS = %i[create resume].freeze

      def self.counted?(workflow)
        workflow.executed_by_background? || (workflow.execution_mode.nil? && !workflow.chat?)
      end

      def initialize(
        check:, root_namespace_id:, workflow_definition:, workflow_id: nil, trigger_source: nil,
        trigger_event_type: nil
      )
        raise ArgumentError, "Unknown check: #{check}" unless CHECKS.include?(check)

        @check = check
        @root_namespace_id = root_namespace_id
        @workflow_definition = workflow_definition
        @workflow_id = workflow_id
        @trigger_source = trigger_source
        @trigger_event_type = trigger_event_type
      end

      def execute
        limit = Gitlab::CurrentSettings.duo_agent_platform_concurrent_sessions_limit
        return ServiceResponse.success if limit <= 0

        active_count = count_on_primary(limit)
        return ServiceResponse.success if active_count.nil? || active_count < limit

        enforced = Feature.enabled?(:duo_agent_platform_concurrent_sessions_limit, :instance)
        log_over_limit(limit, enforced)
        return ServiceResponse.success unless enforced

        ServiceResponse.error(
          message: s_('DuoAgentPlatform|GitLab Duo Agent Platform has reached the maximum number of concurrent ' \
            'sessions for this instance. Try again later, or contact your administrator.'),
          reason: :instance_concurrent_session_limit
        )
      end

      private

      attr_reader :check, :root_namespace_id, :workflow_definition, :workflow_id, :trigger_source,
        :trigger_event_type

      def count_on_primary(limit)
        sessions = Workflow
          .counted_for_concurrency
          .in_status_group(:active)
          .updated_after(ACTIVITY_WINDOW.ago)
          .limit(limit)

        ::Gitlab::Database::LoadBalancing::SessionMap
          .current(Workflow.load_balancer)
          .use_primary { sessions.count }
      rescue ActiveRecord::QueryCanceled => e # rubocop:disable Database/RescueQueryCanceled -- the limit is a soft cap, so a slow count must not refuse the session
        Gitlab::ErrorTracking.track_exception(e)
        nil
      end

      def log_over_limit(limit, enforced)
        Gitlab::AppLogger.info(
          build_structured_payload_labkit(
            message: 'Duo Agent Platform session over the instance concurrent session limit',
            Labkit::Fields::GL_ROOT_NAMESPACE_ID => root_namespace_id,
            Labkit::Fields::DUO_WORKFLOW_DEFINITION => workflow_definition,
            Labkit::Fields::DUO_WORKFLOW_ID => workflow_id,
            max_concurrent_sessions: limit,
            enforced: enforced,
            session_limit_check: check.to_s,
            trigger_source: (trigger_source || :human).to_s,
            trigger_event_type: trigger_event_type&.to_s
          )
        )
      end
    end
  end
end
