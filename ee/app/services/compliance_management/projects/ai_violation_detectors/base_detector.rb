# frozen_string_literal: true

module ComplianceManagement
  module Projects
    module AiViolationDetectors
      # Base class for detectors that raise compliance violations from AI audit events.
      #
      # Unlike ViolationDetectors::BaseDetector, the event may exist in ClickHouse only, so the
      # violation points at it by its UUID, its time and its session (a Duo workflow or an AI
      # governance session), not by an id.
      class BaseDetector
        attr_reader :project, :control, :audit_event

        class << self
          # @note Cheap, in-memory check on the event alone, so the scheduler only enqueues work
          #   for events that can be violations.
          def candidate?(_audit_event)
            raise Gitlab::AbstractMethodError
          end

          # @note The only `details` keys the scheduler passes on to the job.
          def details_keys
            []
          end

          def details_of(audit_event)
            (audit_event.details || {}).to_h.stringify_keys
          end
        end

        # @note audit_event is an unsaved event rebuilt from the job arguments.
        def initialize(project, control, audit_event)
          @project = project
          @control = control
          @audit_event = audit_event
        end

        def detect_violations
          return unless self.class.candidate?(audit_event) && violation?

          find_or_create_violation
        end

        private

        def violation?
          raise Gitlab::AbstractMethodError
        end

        def details
          @details ||= self.class.details_of(audit_event)
        end

        # @note The unique index on the event and control makes a retried or concurrent job find the
        #   violation another run created instead of adding a second one.
        def find_or_create_violation
          existing_violation || create_violation
        rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
          existing_violation || raise
        end

        def existing_violation
          ::ComplianceManagement::Projects::ComplianceViolation
            .find_for_ai_audit_event(audit_event.cloud_event_id, control.id)
        end

        def create_violation
          ::ComplianceManagement::Projects::ComplianceViolation.create!(
            project: project,
            namespace_id: project.namespace_id,
            compliance_control: control,
            audit_event_table_name: :ai_audit_events,
            audit_event_cloud_id: audit_event.cloud_event_id,
            audit_event_created_at: audit_event.created_at,
            **session_key,
            status: :detected
          )
        end

        # @note An event may carry both keys while events are dual-written; the violation points at
        #   one session, and the workflow is the one the report and the derived event follow.
        def session_key
          if audit_event.workflow_id
            { workflow_id: audit_event.workflow_id }
          else
            { ai_governance_session_id: audit_event.ai_governance_session_id }
          end
        end
      end
    end
  end
end
