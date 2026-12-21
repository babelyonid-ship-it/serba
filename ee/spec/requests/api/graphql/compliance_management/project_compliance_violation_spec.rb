# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Getting a project compliance violation', feature_category: :compliance_management do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let(:violation_params) { { id: global_id_of(violation1) } }
  let(:query) { graphql_query_for('projectComplianceViolation', violation_params, fields) }
  let_it_be(:group) { create(:group, :public) }
  let_it_be(:project) { create(:project, :public, group: group) }

  let_it_be(:framework) { create(:compliance_framework, namespace: group) }
  let_it_be(:requirement) { create(:compliance_requirement, namespace: group, framework: framework) }
  let_it_be(:control1) { create(:compliance_requirements_control, compliance_requirement: requirement) }
  let_it_be(:control2) do
    create(:compliance_requirements_control, :project_visibility_not_internal, compliance_requirement: requirement)
  end

  let_it_be(:audit_event1) { create(:audit_events_project_audit_event, project_id: project.id) }
  let_it_be(:audit_event2) { create(:audit_events_group_audit_event, group_id: group.id) }

  let_it_be(:violation1) do
    create(:project_compliance_violation, namespace: group, project: project,
      audit_event_id: audit_event1.id,
      audit_event_table_name: :project_audit_events,
      compliance_control: control1,
      status: 0
    )
  end

  let_it_be(:violation2) do
    create(:project_compliance_violation, namespace: group, project: project,
      audit_event_id: audit_event2.id,
      audit_event_table_name: :group_audit_events,
      compliance_control: control2,
      status: 1
    )
  end

  let(:fields) do
    <<~GRAPHQL
      id
      createdAt
      status
      complianceControl {
        id
        name
      }
      project {
        id
        name
      }
      auditEvent {
        id
        eventName
        targetId
        targetDetails
        targetType
        details
        ipAddress
        entityPath
        entityId
        entityType
        author {
          id
          name
        }
        project {
          id
          name
        }
        group {
          id
          name
        }
        user {
          id
          name
        }
      }
    GRAPHQL
  end

  let(:violation1_output) do
    get_violation_output(violation1)
  end

  def get_violation_output(violation)
    {
      'id' => violation.to_global_id.to_s,
      'createdAt' => violation.created_at.iso8601,
      'status' => violation.status.to_s.upcase,
      'project' => {
        'id' => violation.project.to_global_id.to_s,
        'name' => violation.project.name
      },
      'complianceControl' => {
        'id' => violation.compliance_control.to_global_id.to_s,
        'name' => violation.compliance_control.name
      },
      'auditEvent' => get_audit_event_output(violation.audit_event)
    }
  end

  def get_audit_event_output(audit_event)
    output = {
      'id' => audit_event.to_global_id.to_s,
      'eventName' => audit_event.event_name,
      'targetId' => audit_event.target_id.to_s,
      'targetDetails' => audit_event.target_details,
      'targetType' => audit_event.target_type,
      'details' => audit_event.details.to_json,
      'ipAddress' => audit_event.ip_address,
      'entityPath' => audit_event.entity_path,
      'entityId' => audit_event.entity_id.to_s,
      'entityType' => audit_event.entity_type,
      'author' => {
        'id' => audit_event.author.to_global_id.to_s,
        'name' => audit_event.author.name
      },
      'user' => {
        'id' => audit_event.user.to_global_id.to_s,
        'name' => audit_event.user.name
      }
    }

    output["project"] = if audit_event.respond_to?(:project)
                          {
                            'id' => audit_event.project.to_global_id.to_s,
                            'name' => audit_event.project.name
                          }
                        end

    output["group"] = if audit_event.respond_to?(:group)
                        {
                          'id' => audit_event.group.to_global_id.to_s,
                          'name' => audit_event.group.name
                        }
                      end

    output
  end

  context 'when the feature is licensed' do
    before do
      stub_licensed_features(group_level_compliance_violations_report: true)
    end

    context 'when the user is authorized' do
      before_all do
        group.add_owner(user)
      end

      it 'returns the project compliance violation' do
        post_graphql(query, current_user: user)

        expect(graphql_data_at(:project_compliance_violation)).to eq(violation1_output)
      end
    end

    context 'when the user is unauthorized' do
      before_all do
        group.add_maintainer(user)
      end

      it 'returns null' do
        post_graphql(query, current_user: user)

        expect(graphql_data_at(:project_compliance_violation)).to be_nil
      end
    end
  end

  context 'for a violation raised from an AI audit event' do
    let_it_be(:workflow) { create(:duo_workflows_workflow, project: project, user: user) }
    let_it_be(:ai_audit_event) do
      create(:audit_events_ai_audit_event, target_project: project, user: user,
        event_name: 'ai_tool_invoked', workflow_id: workflow.id, created_at: Time.utc(2026, 12, 1, 10, 0, 0, 123456),
        details: { 'tool_name' => 'run_command', 'approval_source' => 'preapproved_config' })
    end

    let_it_be(:ai_violation) do
      create(:project_compliance_violation, :ai_audit_event, namespace: group, project: project,
        compliance_control: control1, workflow_id: workflow.id,
        audit_event_cloud_id: ai_audit_event.cloud_event_id,
        audit_event_created_at: ai_audit_event.created_at)
    end

    let(:violation_params) { { id: global_id_of(ai_violation) } }
    let(:fields) do
      <<~GRAPHQL
        id
        aiAuditEventId
        auditEvent {
          id
          createdAt
          eventName
          details
          author { id }
          targetId
          targetType
          targetDetails
          entityId
          entityType
          entityPath
          project { id }
        }
        aiAuditEvent {
          id
          eventName
          workflowId
          details
        }
        aiGovernanceSession {
          id
        }
      GRAPHQL
    end

    before do
      stub_licensed_features(
        group_level_compliance_violations_report: true,
        group_level_compliance_dashboard: true,
        project_level_compliance_dashboard: true,
        custom_roles: true
      )
      allow(Gitlab::ClickHouse).to receive(:globally_enabled_for_analytics?).and_return(false)
    end

    context 'when the user can read the violation and the AI audit event' do
      before_all do
        group.add_owner(user)
      end

      it 'returns the violation, what it recorded about the event, and the event', :aggregate_failures do
        post_graphql(query, current_user: user)

        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:project_compliance_violation)).to eq(
          'id' => ai_violation.to_global_id.to_s,
          'aiAuditEventId' => ai_audit_event.cloud_event_id,
          'auditEvent' => {
            'id' => "gid://gitlab/AuditEvents::AiAuditEvent/#{ai_audit_event.cloud_event_id}",
            'createdAt' => '2026-12-01T10:00:00Z',
            'eventName' => nil,
            'details' => nil,
            'author' => nil,
            'targetId' => workflow.id.to_s,
            'targetType' => 'Ai::DuoWorkflows::Workflow',
            'targetDetails' => "Agent session #{workflow.id}",
            'entityId' => project.id.to_s,
            'entityType' => 'Project',
            'entityPath' => project.full_path,
            'project' => { 'id' => project.to_global_id.to_s }
          },
          'aiAuditEvent' => {
            'id' => ai_audit_event.cloud_event_id,
            'eventName' => 'ai_tool_invoked',
            'workflowId' => workflow.id.to_s,
            'details' => { 'tool_name' => 'run_command', 'approval_source' => 'preapproved_config' }
          },
          'aiGovernanceSession' => nil
        )
      end

      it 'returns the violation without the AI audit event when ClickHouse fails', :aggregate_failures do
        allow(Gitlab::ClickHouse).to receive(:globally_enabled_for_analytics?).and_return(true)
        error = ClickHouse::Client::DatabaseError.new('memory limit exceeded')
        allow(ClickHouse::Client).to receive(:select).and_raise(error)

        expect(Gitlab::ErrorTracking).to receive(:track_exception)
          .with(error, compliance_violation_id: ai_violation.id)

        post_graphql(query, current_user: user)

        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:project_compliance_violation, :id)).to eq(ai_violation.to_global_id.to_s)
        expect(graphql_data_at(:project_compliance_violation, :ai_audit_event)).to be_nil
      end

      it 'returns no AI audit event when the event is not stored' do
        AuditEvents::AiAuditEvent.where(cloud_event_id: ai_audit_event.cloud_event_id).delete_all

        post_graphql(query, current_user: user)

        expect(graphql_data_at(:project_compliance_violation, :ai_audit_event)).to be_nil
        expect(graphql_data_at(:project_compliance_violation, :ai_audit_event_id)).to eq(ai_audit_event.cloud_event_id)
      end

      context 'when the session no longer exists' do
        before do
          ComplianceManagement::Projects::ComplianceViolation.where(id: ai_violation.id)
            .update_all(workflow_id: non_existing_record_id)
        end

        it 'returns the violation without the AI audit event', :aggregate_failures do
          post_graphql(query, current_user: user)

          expect(graphql_errors).to be_nil
          expect(graphql_data_at(:project_compliance_violation,
            :ai_audit_event_id)).to eq(ai_audit_event.cloud_event_id)
          expect(graphql_data_at(:project_compliance_violation, :ai_audit_event)).to be_nil
        end
      end

      context 'when the session is a chat' do
        before do
          Ai::DuoWorkflows::Workflow.where(id: workflow.id).update_all(workflow_definition: 'chat')
        end

        it 'returns the AI audit event, like the governance report' do
          post_graphql(query, current_user: user)

          expect(graphql_data_at(:project_compliance_violation, :ai_audit_event, :id))
            .to eq(ai_audit_event.cloud_event_id)
        end
      end

      context 'when the session is a private messaging session' do
        before do
          Ai::DuoWorkflows::Workflow.where(id: workflow.id)
            .update_all(messaging_callback_context: { 'adapter' => 'slack' })
        end

        it 'returns no AI audit event' do
          post_graphql(query, current_user: user)

          expect(graphql_data_at(:project_compliance_violation, :ai_audit_event)).to be_nil
        end
      end
    end

    context 'when the user can read the violation but not the AI audit event' do
      let_it_be(:violations_reader) { create(:user) }
      let_it_be(:member_role) { create(:member_role, :guest, :read_compliance_dashboard, namespace: group) }

      before_all do
        create(:group_member, :guest, member_role: member_role, user: violations_reader, group: group)
      end

      it 'returns the violation without the AI audit event', :aggregate_failures do
        post_graphql(query, current_user: violations_reader)

        expect(graphql_data_at(:project_compliance_violation, :id)).to eq(ai_violation.to_global_id.to_s)
        expect(graphql_data_at(:project_compliance_violation, :ai_audit_event)).to be_nil
      end
    end

    context 'when the violation was raised from a regular audit event' do
      let(:violation_params) { { id: global_id_of(violation1) } }

      before_all do
        group.add_owner(user)
      end

      it 'returns no AI audit event', :aggregate_failures do
        post_graphql(query, current_user: user)

        expect(graphql_data_at(:project_compliance_violation, :ai_audit_event_id)).to be_nil
        expect(graphql_data_at(:project_compliance_violation, :ai_audit_event)).to be_nil
        expect(graphql_data_at(:project_compliance_violation, :ai_governance_session)).to be_nil
        expect(graphql_data_at(:project_compliance_violation, :audit_event, :id)).to eq(audit_event1.to_global_id.to_s)
      end
    end

    context 'when the violation was raised from an AI governance session of an external agent' do
      let_it_be(:session) do
        create(:ai_governance_session, :mcp, namespace: project.project_namespace, project: project, user: user)
      end

      let_it_be(:session_audit_event) do
        create(:audit_events_ai_audit_event, target_project: project, user: user, event_name: 'ai_tool_invoked',
          workflow_id: nil, ai_governance_session_id: session.id, created_at: Time.utc(2026, 12, 2, 10, 0, 0),
          details: { 'tool_name' => 'delete_branch', 'approval_source' => 'preapproved_config' })
      end

      let_it_be(:session_violation) do
        create(:project_compliance_violation, :ai_governance_session_audit_event, namespace: group, project: project,
          compliance_control: control1, ai_governance_session_id: session.id,
          audit_event_cloud_id: session_audit_event.cloud_event_id,
          audit_event_created_at: session_audit_event.created_at)
      end

      let(:violation_params) { { id: global_id_of(session_violation) } }
      let(:fields) do
        <<~GRAPHQL
          aiAuditEventId
          auditEvent {
            targetId
            targetType
            targetDetails
          }
          aiAuditEvent {
            id
            workflowId
            sessionId
          }
          aiGovernanceSession {
            id
            sessionId
            source
          }
        GRAPHQL
      end

      context 'when the user can read the violation and the AI audit event' do
        before_all do
          group.add_owner(user)
        end

        it 'returns the session the violation recorded, the event, and the session', :aggregate_failures do
          post_graphql(query, current_user: user)

          expect(graphql_errors).to be_nil
          expect(graphql_data_at(:project_compliance_violation)).to eq(
            'aiAuditEventId' => session_audit_event.cloud_event_id,
            'auditEvent' => {
              'targetId' => session.id.to_s,
              'targetType' => 'Ai::Governance::Session',
              'targetDetails' => 'External agent session'
            },
            'aiAuditEvent' => {
              'id' => session_audit_event.cloud_event_id,
              'workflowId' => nil,
              'sessionId' => session.to_global_id.to_s
            },
            'aiGovernanceSession' => {
              'id' => session.to_global_id.to_s,
              'sessionId' => session.external_xid,
              'source' => 'MCP'
            }
          )
        end

        it 'looks the event up by the session in ClickHouse when it serves AI audit events' do
          allow(Gitlab::ClickHouse).to receive(:globally_enabled_for_analytics?).and_return(true)
          expect(AuditEvents::AiAuditEvents::ClickHouseFinder).to receive(:find_event)
            .with(workflow_id: nil, ai_governance_session_id: session.id,
              cloud_event_id: session_audit_event.cloud_event_id, created_at: session_audit_event.created_at)
            .and_return(nil)

          post_graphql(query, current_user: user)

          expect(graphql_errors).to be_nil
        end

        context 'when the session no longer exists' do
          before do
            ComplianceManagement::Projects::ComplianceViolation.where(id: session_violation.id)
              .update_all(ai_governance_session_id: non_existing_record_id)
          end

          it 'returns the violation without the event or the session', :aggregate_failures do
            post_graphql(query, current_user: user)

            expect(graphql_errors).to be_nil
            expect(graphql_data_at(:project_compliance_violation, :ai_audit_event_id))
              .to eq(session_audit_event.cloud_event_id)
            expect(graphql_data_at(:project_compliance_violation, :ai_audit_event)).to be_nil
            expect(graphql_data_at(:project_compliance_violation, :ai_governance_session)).to be_nil
          end
        end

        context 'when the session is a private messaging session' do
          before do
            Ai::Governance::Session.where(id: session.id).update_all(private_messaging: true)
          end

          it 'returns no AI audit event and no session, like the Duo workflow branch', :aggregate_failures do
            post_graphql(query, current_user: user)

            expect(graphql_data_at(:project_compliance_violation, :ai_audit_event)).to be_nil
            expect(graphql_data_at(:project_compliance_violation, :ai_governance_session)).to be_nil
          end
        end

        context 'when the session has no project' do
          before do
            Ai::Governance::Session.where(id: session.id).update_all(project_id: nil)
          end

          it 'returns the violation without the event or the session', :aggregate_failures do
            post_graphql(query, current_user: user)

            expect(graphql_errors).to be_nil
            expect(graphql_data_at(:project_compliance_violation, :ai_audit_event_id))
              .to eq(session_audit_event.cloud_event_id)
            expect(graphql_data_at(:project_compliance_violation, :ai_audit_event)).to be_nil
            expect(graphql_data_at(:project_compliance_violation, :ai_governance_session)).to be_nil
          end
        end

        context 'when the session is a GitLab Duo session, which a violation records by its workflow' do
          let_it_be(:duo_session) do
            create(:ai_governance_session, namespace: project.project_namespace, project: project, user: user)
          end

          before do
            ComplianceManagement::Projects::ComplianceViolation.where(id: session_violation.id)
              .update_all(ai_governance_session_id: duo_session.id)
            AuditEvents::AiAuditEvent.where(cloud_event_id: session_audit_event.cloud_event_id)
              .update_all(ai_governance_session_id: duo_session.id)
          end

          it 'returns no AI audit event and no session', :aggregate_failures do
            post_graphql(query, current_user: user)

            expect(graphql_errors).to be_nil
            expect(graphql_data_at(:project_compliance_violation, :ai_audit_event)).to be_nil
            expect(graphql_data_at(:project_compliance_violation, :ai_governance_session)).to be_nil
          end
        end
      end

      context 'when the user can read agent artifacts of the project but not of the group' do
        let_it_be(:project_owner) { create(:user) }

        before_all do
          project.add_owner(project_owner)
        end

        before do
          stub_licensed_features(
            group_level_compliance_violations_report: true,
            project_level_compliance_violations_report: true,
            project_level_compliance_dashboard: true
          )
        end

        it 'returns the event and the session', :aggregate_failures do
          post_graphql(query, current_user: project_owner)

          expect(graphql_errors).to be_nil
          expect(graphql_data_at(:project_compliance_violation, :ai_audit_event, :id))
            .to eq(session_audit_event.cloud_event_id)
          expect(graphql_data_at(:project_compliance_violation, :ai_governance_session, :id))
            .to eq(session.to_global_id.to_s)
        end
      end

      context 'when the user can read the violation but not the AI audit event' do
        let_it_be(:violations_reader) { create(:user) }
        let_it_be(:member_role) { create(:member_role, :guest, :read_compliance_dashboard, namespace: group) }

        before_all do
          create(:group_member, :guest, member_role: member_role, user: violations_reader, group: group)
        end

        it 'returns the violation without the event or the session', :aggregate_failures do
          post_graphql(query, current_user: violations_reader)

          expect(graphql_data_at(:project_compliance_violation, :ai_audit_event_id))
            .to eq(session_audit_event.cloud_event_id)
          expect(graphql_data_at(:project_compliance_violation, :ai_audit_event)).to be_nil
          expect(graphql_data_at(:project_compliance_violation, :ai_governance_session)).to be_nil
        end
      end
    end
  end

  context 'when the feature is not licensed' do
    before_all do
      group.add_owner(user)
    end

    before do
      stub_licensed_features(group_level_compliance_violations_report: false)
    end

    it 'returns null' do
      post_graphql(query, current_user: user)

      expect(graphql_data_at(:project_compliance_violation)).to be_nil
    end
  end
end
