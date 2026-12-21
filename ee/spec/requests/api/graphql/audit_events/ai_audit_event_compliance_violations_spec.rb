# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Querying the compliance violations of AI audit events', feature_category: :compliance_management do
  include GraphqlHelpers

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:owner) { create(:user, owner_of: group) }
  let_it_be(:workflow) { create(:duo_workflows_workflow, project: project, user: owner) }
  let_it_be(:artifact) { create(:duo_workflow_session_artifact, workflow: workflow, workflow_updated_at: 1.minute.ago) }
  let_it_be(:framework) { create(:compliance_framework, namespace: group) }
  let_it_be(:requirement) { create(:compliance_requirement, namespace: group, framework: framework) }
  let_it_be(:control) { create(:compliance_requirements_control, compliance_requirement: requirement) }

  let_it_be(:violating_event) { create_event }
  let_it_be(:other_event) { create_event }
  let_it_be(:violation) { create_violation(violating_event) }

  let(:query) do
    <<~GRAPHQL
      query {
        project(fullPath: "#{project.full_path}") {
          duoWorkflowSessionArtifacts(workflowId: "#{workflow.to_global_id}") {
            nodes {
              auditEvents {
                nodes {
                  id
                  complianceViolations {
                    id
                    status
                    webUrl
                    complianceControl { id name }
                  }
                }
              }
            }
          }
        }
      }
    GRAPHQL
  end

  def create_event
    create(:audit_events_ai_audit_event, target_project: project, user: owner, workflow_id: workflow.id,
      event_name: 'ai_tool_invoked', created_at: 1.minute.ago)
  end

  def create_violation(event, compliance_control: control)
    create(:project_compliance_violation, :ai_audit_event, project: project, namespace: group,
      compliance_control: compliance_control, workflow_id: workflow.id,
      audit_event_cloud_id: event.cloud_event_id, audit_event_created_at: event.created_at)
  end

  def violations_by_event
    graphql_data.dig('project', 'duoWorkflowSessionArtifacts', 'nodes', 0, 'auditEvents', 'nodes')
      .to_h { |node| [node['id'], node['complianceViolations']] }
  end

  before do
    stub_licensed_features(
      group_level_compliance_dashboard: true,
      project_level_compliance_dashboard: true,
      group_level_compliance_violations_report: true,
      project_level_compliance_violations_report: true,
      custom_roles: true
    )
    allow(::Gitlab::ClickHouse).to receive(:globally_enabled_for_analytics?).and_return(false)
  end

  it 'returns the violations of each event', :aggregate_failures do
    post_graphql(query, current_user: owner)

    expect(graphql_errors).to be_nil
    expect(violations_by_event).to eq(
      violating_event.cloud_event_id => [{
        'id' => violation.to_global_id.to_s,
        'status' => 'DETECTED',
        'webUrl' => Gitlab::UrlBuilder.build(violation),
        'complianceControl' => { 'id' => control.to_global_id.to_s, 'name' => control.name }
      }],
      other_event.cloud_event_id => []
    )
  end

  it 'does not run a query per event or per violation, counting cached queries too' do
    post_graphql(query, current_user: owner)
    control_count = ActiveRecord::QueryRecorder.new(skip_cached: false) { post_graphql(query, current_user: owner) }

    2.times do
      other_control = create(:compliance_requirements_control, namespace: group,
        name: 'delete_tools_require_approval',
        expression: { operator: '=', field: 'delete_tools_require_approval', value: true }.to_json)
      create_violation(create_event, compliance_control: other_control)
    end

    expect { post_graphql(query, current_user: owner) }.not_to exceed_all_query_limit(control_count)
  end

  context 'when the user can read the AI audit events but not the violations' do
    let_it_be(:artifacts_reader) { create(:user) }
    let_it_be(:member_role) { create(:member_role, :guest, :read_agent_artifacts, namespace: group) }

    before_all do
      create(:group_member, :guest, member_role: member_role, user: artifacts_reader, group: group)
    end

    it 'returns no violations' do
      post_graphql(query, current_user: artifacts_reader)

      expect(violations_by_event).to eq(violating_event.cloud_event_id => [], other_event.cloud_event_id => [])
    end
  end
end
