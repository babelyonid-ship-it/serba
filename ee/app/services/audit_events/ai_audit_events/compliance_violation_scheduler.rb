# frozen_string_literal: true

module AuditEvents
  module AiAuditEvents
    # Enqueues compliance violation detection for stored AI audit events that can be violations.
    #
    # Only events of an agent session in a project are checked: a Duo Agent Platform workflow or a
    # session the GitLab CLI syncs. Most events are dropped by in-memory checks, and only candidates
    # in a project with detection on and licensed cost a job. The worker, which retries, checks the
    # project's controls.
    class ComplianceViolationScheduler
      EVENT_ATTRIBUTES = %w[
        cloud_event_id event_name author_id project_id workflow_id ai_governance_session_id
      ].freeze

      SKIPPED_COUNTER = Gitlab::Metrics.counter(
        :gitlab_ai_compliance_violation_detection_skipped_total,
        'AI audit event candidates for violation detection that were not scheduled, by reason'
      )

      SCHEDULED_COUNTER = Gitlab::Metrics.counter(
        :gitlab_ai_compliance_violation_detection_scheduled_total,
        'AI audit events scheduled for compliance violation detection'
      )

      def initialize(audit_events)
        @audit_events = audit_events
      end

      def execute
        batches = audit_events.select { |audit_event| candidate?(audit_event) }
          .group_by(&:project_id)
          .filter_map { |project_id, candidates| schedulable_batch(project_id, candidates) }

        with_verified_sessions(batches).each { |project, candidates| enqueue(project, candidates) }
      end

      private

      attr_reader :audit_events

      def candidate?(audit_event)
        return false unless audit_event.project_id
        return false unless audit_event.workflow_id || audit_event.ai_governance_session_id
        return false unless ::Gitlab::UUID.uuid?(audit_event.cloud_event_id.to_s)
        return false unless audit_event.created_at

        detectors = ::ComplianceManagement::Projects::AiViolationDetectors::Registry
          .detectors_for(compliance_controls(audit_event.event_name))

        detectors.any? { |detector| detector.candidate?(audit_event) }
      end

      def schedulable_batch(project_id, candidates)
        project = Project.find_by_id(project_id)
        reason = skip_reason(project)
        return [project, candidates] unless reason

        SKIPPED_COUNTER.increment({ reason: reason }, candidates.size)
        nil
      end

      # @note A session-keyed event says nothing about which client wrote it, so only a session the
      #   GitLab CLI created is trusted; a session id with no row counts as untrusted too.
      def with_verified_sessions(batches)
        session_ids = batches.flat_map { |_project, candidates| session_ids_of(candidates) }.uniq
        return batches if session_ids.empty?

        trusted = ::Ai::Governance::Session.glab_external.id_in(session_ids).pluck_primary_key.to_set

        batches.filter_map do |project, candidates|
          verified, unverified = candidates.partition do |event|
            event.workflow_id || trusted.include?(event.ai_governance_session_id)
          end
          SKIPPED_COUNTER.increment({ reason: :session_source_not_trusted }, unverified.size) if unverified.any?

          [project, verified] if verified.any?
        end
      end

      def session_ids_of(candidates)
        candidates.filter_map { |event| event.ai_governance_session_id unless event.workflow_id }
      end

      def enqueue(project, candidates)
        ::Gitlab::ApplicationContext.with_context(project: project) do
          ::ComplianceManagement::AiAuditEventViolationDetectionWorker.perform_async(
            project.id, candidates.map { |audit_event| job_attributes(audit_event) }
          )
        end

        SCHEDULED_COUNTER.increment({}, candidates.size)
      end

      def skip_reason(project)
        return :project_not_found unless project
        return :feature_flag_disabled unless detection_enabled?(project)

        :unlicensed unless project.licensed_feature_available?(:project_level_compliance_violations_report)
      end

      def detection_enabled?(project)
        ::Feature.enabled?(:ai_compliance_violation_detection, project.root_ancestor)
      end

      def compliance_controls(event_name)
        @compliance_controls ||= {}
        @compliance_controls.fetch(event_name) do
          @compliance_controls[event_name] =
            Array(::Gitlab::Audit::Type::Definition.get(event_name)&.compliance_controls)
        end
      end

      # @note Sidekiq accepts only native JSON types. `created_at` keeps microseconds, because the
      #   violation records the event's exact time to find it again.
      def job_attributes(audit_event)
        audit_event.attributes.slice(*EVENT_ATTRIBUTES).merge(
          'created_at' => audit_event.created_at.utc.iso8601(6),
          'ip_address' => audit_event.ip_address&.to_s,
          'details' => details_for_detection(audit_event)
        )
      end

      def details_for_detection(audit_event)
        keys = ::ComplianceManagement::Projects::AiViolationDetectors::Registry.details_keys |
          ::Ai::DuoWorkflows::IngestAuditEventsService::RESERVED_HUMAN_AUTHOR_KEYS

        (audit_event.details || {}).to_h.stringify_keys.slice(*keys).as_json
      end
    end
  end
end
