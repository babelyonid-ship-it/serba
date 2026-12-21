# frozen_string_literal: true

module Types
  module ComplianceManagement
    module Projects
      class ComplianceViolationType < ::Types::BaseObject
        graphql_name 'ProjectComplianceViolation'
        description 'Compliance violation for a project.'

        implements Types::Notes::NoteableInterface
        implements Types::TodoableInterface

        authorize :read_compliance_violations_report
        authorize_granular_token permissions: :read_compliance_violations_report,
          boundary: :project, boundary_type: :project

        field :id, GraphQL::Types::ID,
          null: false, description: 'Compliance violation ID.'

        field :created_at, Types::TimeType,
          null: false, description: 'Timestamp when the violation was detected.'

        field :project, ::Types::ProjectType,
          null: false, description: 'Project of the compliance violation.'

        field :compliance_control, ::Types::ComplianceManagement::ComplianceRequirementsControlType,
          null: false, description: 'Compliance control of the violation.'

        field :status, ::Types::ComplianceManagement::Projects::ComplianceViolationStatusEnum,
          null: false, description: 'Compliance violation status of the project.'

        field :audit_event, Types::AuditEvents::AuditEventType,
          null: false,
          description: 'Audit event related to the violation. For a violation raised from an AI audit event, ' \
            'only the fields recorded on the violation are set, and `aiAuditEvent` returns the event.'

        # rubocop:disable GraphQL/ExtractType -- The ID stays readable when aiAuditEvent, which is
        # permission-gated and resolved for one violation per request, cannot return the event.
        field :ai_audit_event_id, GraphQL::Types::ID,
          null: true,
          method: :audit_event_cloud_id,
          experiment: { milestone: '19.7' },
          description: 'ID of the AI audit event the violation was raised from. ' \
            'Null for a violation raised from another audit event.'

        field :ai_audit_event, Types::AuditEvents::AiAuditEventType,
          null: true,
          experiment: { milestone: '19.7' },
          description: 'AI audit event the violation was raised from. Requires `read_agent_artifacts` on the ' \
            'session\'s project or group. Null for a violation raised from another audit event. ' \
            'This field can only be resolved for one violation in any single request.' do
          extension ::Gitlab::Graphql::Limit::FieldCallCount, limit: 1
        end

        field :ai_governance_session, ::Types::Ai::Governance::SessionType,
          null: true,
          experiment: { milestone: '19.8' },
          description: 'AI governance session of an external agent the violation was raised from. ' \
            'Requires `read_agent_artifacts` on the session\'s project. ' \
            'Null for a violation raised from a GitLab Duo session or from another audit event. ' \
            'This field can only be resolved for one violation in any single request.' do
          extension ::Gitlab::Graphql::Limit::FieldCallCount, limit: 1
        end
        # rubocop:enable GraphQL/ExtractType

        field :issues, Types::IssueType.connection_type,
          null: true,
          description: 'Project issues linked to the violation.'

        def web_url
          Gitlab::UrlBuilder.build(object)
        end

        def audit_event
          return object.audit_event unless object.ai_audit_events?

          ::ComplianceManagement::Projects::AiAuditEventReference.new(object)
        end

        # @note Authorizes like the governance report (SessionArtifactType#audit_events): the workflow
        #   policy grants read_agent_artifacts only for non-chat sessions, which would hide chat events.
        #   A failed lookup returns null, so the rest of the violation still loads.
        def ai_audit_event
          return unless object.ai_audit_events?

          session_key = readable_session_key
          return unless session_key

          ::AuditEvents::AiAuditEvents::Finder.find_event(
            **session_key,
            cloud_event_id: object.audit_event_cloud_id,
            created_at: object.audit_event_created_at
          )
        rescue ::ClickHouse::Client::Error, *::Gitlab::HTTP::HTTP_ERRORS => e
          ::Gitlab::ErrorTracking.track_exception(e, compliance_violation_id: object.id)
          nil
        end

        # @note Checks read_agent_artifacts on the session's project, the ability the project-level governance
        #   report requires. A session without a project is denied: a violation's event has the project of
        #   its session. A GitLab Duo session is excluded because its violation records the workflow instead.
        def ai_governance_session
          return unless object.ai_audit_events? && object.ai_governance_session_id

          session = object.ai_governance_session
          return if session.nil? || session.gitlab_duo? || session.private_messaging
          return unless Ability.allowed?(current_user, :read_agent_artifacts, session.project)

          session
        end

        private

        def readable_session_key
          return readable_workflow_key if object.workflow_id

          session = ai_governance_session
          { ai_governance_session_id: session.id } if session
        end

        def readable_workflow_key
          workflow = ::Ai::DuoWorkflows::Workflow.find_by_id(object.workflow_id)
          return unless workflow&.resource_parent && !workflow.private_messaging_session?
          return unless Ability.allowed?(current_user, :read_agent_artifacts, workflow.resource_parent)

          { workflow_id: object.workflow_id }
        end
      end
    end
  end
end
