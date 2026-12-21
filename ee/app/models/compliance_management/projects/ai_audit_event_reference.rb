# frozen_string_literal: true

module ComplianceManagement
  module Projects
    # What a compliance violation records about the AI audit event it was raised from, shaped like a
    # regular audit event so ProjectComplianceViolation.auditEvent, which is not nullable, can return it.
    # It holds only facts stored on the violation; the event itself is ProjectComplianceViolation.aiAuditEvent.
    class AiAuditEventReference
      WORKFLOW_TARGET_TYPE = 'Ai::DuoWorkflows::Workflow'
      AI_GOVERNANCE_SESSION_TARGET_TYPE = 'Ai::Governance::Session'

      delegate :project, to: :violation

      def initialize(violation)
        @violation = violation
      end

      def to_global_id
        ::Gitlab::GlobalId.build(model_name: ::AuditEvents::AiAuditEvent.name, id: violation.audit_event_cloud_id)
      end

      def created_at
        violation.audit_event_created_at
      end

      def target_id
        violation.workflow_id || violation.ai_governance_session_id
      end

      def target_type
        violation.workflow_id ? WORKFLOW_TARGET_TYPE : AI_GOVERNANCE_SESSION_TARGET_TYPE
      end

      def target_details
        return "Agent session #{violation.workflow_id}" if violation.workflow_id

        'External agent session'
      end

      def entity_id
        violation.project_id
      end

      def entity_type
        'Project'
      end

      def entity_path
        project.full_path
      end

      # @note These are not stored on the violation. Read them from the AI audit event.
      def author; end
      def user; end
      def event_name; end
      def details; end
      def ip_address; end

      private

      attr_reader :violation
    end
  end
end
