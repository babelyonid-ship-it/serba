# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ComplianceManagement::Projects::AiViolationAuditEventService, feature_category: :compliance_management do
  let_it_be(:project) { create(:project, :in_group) }
  let_it_be(:user) { create(:user) }
  let_it_be(:workflow) { create(:duo_workflows_workflow, project: project, user: user) }
  let_it_be(:control) do
    create(:compliance_requirements_control, namespace: project.root_namespace,
      name: 'delete_tools_require_approval',
      expression: { operator: '=', field: 'delete_tools_require_approval', value: true }.to_json)
  end

  let_it_be(:violation) do
    create(:project_compliance_violation, :ai_audit_event,
      project: project, namespace: project.namespace, compliance_control: control, workflow_id: workflow.id)
  end

  let(:triggering_event) do
    AuditEvents::AiAuditEvent.new(
      cloud_event_id: violation.audit_event_cloud_id,
      event_name: 'ai_tool_invoked',
      created_at: Time.utc(2026, 12, 1, 10, 0, 0, 123000),
      author_id: user.id,
      project_id: project.id,
      workflow_id: workflow.id,
      ip_address: '127.0.0.1',
      details: { 'tool_name' => 'run_command', 'approval_source' => 'preapproved_config' }
    )
  end

  subject(:execute) { described_class.new([[violation, control, triggering_event]]).execute }

  before do
    allow(Gitlab::ClickHouse).to receive(:globally_enabled_for_analytics?).and_return(false)
    allow(AuditEvents::AiAuditEvents::Settings).to receive(:storage_enabled?).and_return(true)
  end

  it 'stores an AI audit event for the violation in the same session', :aggregate_failures do
    expect { execute }.to change { AuditEvents::AiAuditEvent.count }.by(1)

    event = AuditEvents::AiAuditEvent.last
    expect(event).to have_attributes(
      event_name: 'ai_compliance_violation_detected',
      created_at: Time.utc(2026, 12, 1, 10, 0, 0, 124000),
      author_id: user.id,
      project_id: project.id,
      workflow_id: workflow.id,
      ai_governance_session_id: nil,
      details: {
        'compliance_violation_id' => violation.id,
        'compliance_control' => 'delete_tools_require_approval',
        'compliance_control_id' => control.id,
        'tool_name' => 'run_command',
        'approval_source' => 'preapproved_config',
        'triggering_event_id' => triggering_event.cloud_event_id,
        'triggering_event_name' => 'ai_tool_invoked'
      }
    )
    expect(event.ip_address.to_s).to eq('127.0.0.1')
    expect(Gitlab::UUID.uuid?(event.cloud_event_id)).to be(true)
  end

  context 'when the violation was raised in a session the GitLab CLI synced' do
    let_it_be(:session) do
      create(:ai_governance_session, :external, namespace: project.group, project: project, user: user,
        source: :claude_code_glab)
    end

    let_it_be(:session_violation) do
      create(:project_compliance_violation, :ai_governance_session_audit_event, project: project,
        namespace: project.namespace, compliance_control: control, ai_governance_session_id: session.id)
    end

    let(:triggering_event) do
      AuditEvents::AiAuditEvent.new(super().attributes.merge(
        'cloud_event_id' => session_violation.audit_event_cloud_id,
        'workflow_id' => nil,
        'ai_governance_session_id' => session.id
      ))
    end

    subject(:execute) { described_class.new([[session_violation, control, triggering_event]]).execute }

    it 'stores the event in that session', :aggregate_failures do
      expect { execute }.to change { AuditEvents::AiAuditEvent.count }.by(1)

      expect(AuditEvents::AiAuditEvent.last).to have_attributes(
        event_name: 'ai_compliance_violation_detected',
        project_id: project.id,
        workflow_id: nil,
        ai_governance_session_id: session.id,
        details: hash_including('compliance_violation_id' => session_violation.id)
      )
    end
  end

  context 'when the tool call carries both keys, as while events are dual-written' do
    let_it_be(:session) do
      create(:ai_governance_session, :external, namespace: project.group, project: project, user: user,
        source: :claude_code_glab)
    end

    let(:triggering_event) do
      AuditEvents::AiAuditEvent.new(super().attributes.merge('ai_governance_session_id' => session.id))
    end

    it 'stores the event on both timelines, although the violation keeps the workflow only' do
      execute

      expect(AuditEvents::AiAuditEvent.last).to have_attributes(
        workflow_id: workflow.id, ai_governance_session_id: session.id
      )
    end
  end

  it 'stores one event when it runs again' do
    execute

    expect { described_class.new([[violation, control, triggering_event]]).execute }
      .not_to change { AuditEvents::AiAuditEvent.count }
  end

  it 'names the control of an existing violation without querying compliance_control', :aggregate_failures do
    existing = ComplianceManagement::Projects::ComplianceViolation.find(violation.id)

    expect(AuditEvents::AiAuditEvents::WriteService).to receive(:new).with(
      [having_attributes(details: hash_including('compliance_control' => control.name))],
      direct_clickhouse_insert: true, buffer_on_backoff: true
    ).and_return(instance_double(AuditEvents::AiAuditEvents::WriteService, execute: nil))

    expect { described_class.new([[existing, control, triggering_event]]).execute }.not_to exceed_query_limit(0)
    expect(existing.association(:compliance_control)).not_to be_loaded
  end

  it 'keeps the person behind a composite identity, as on the tool call' do
    triggering_event.details = triggering_event.details.merge(
      'human_author_id' => user.id, 'human_author_name' => user.name, 'human_author_username' => user.username
    )

    execute

    expect(AuditEvents::AiAuditEvent.last.details).to include(
      'human_author_id' => user.id, 'human_author_name' => user.name, 'human_author_username' => user.username
    )
  end

  context 'with several violations' do
    let_it_be(:other_violation) do
      create(:project_compliance_violation, :ai_audit_event,
        project: project, namespace: project.namespace, compliance_control: control, workflow_id: workflow.id)
    end

    let(:other_event) do
      AuditEvents::AiAuditEvent.new(
        triggering_event.attributes.merge('cloud_event_id' => other_violation.audit_event_cloud_id)
      )
    end

    it 'stores an event for each in one write' do
      expect(AuditEvents::AiAuditEvents::WriteService).to receive(:new)
        .once.with(
          contain_exactly(
            having_attributes(details: hash_including('compliance_violation_id' => violation.id)),
            having_attributes(details: hash_including('compliance_violation_id' => other_violation.id))
          ),
          direct_clickhouse_insert: true, buffer_on_backoff: true
        ).and_call_original

      detections = [[violation, control, triggering_event], [other_violation, control, other_event]]
      expect { described_class.new(detections).execute }
        .to change { AuditEvents::AiAuditEvent.count }.by(2)
    end
  end

  context 'when ClickHouse is enabled', :clean_gitlab_redis_shared_state do
    before do
      allow(Gitlab::ClickHouse).to receive(:globally_enabled_for_analytics?).and_return(true)
    end

    it 'inserts the event directly, without the write buffer', :aggregate_failures do
      expect(AuditEvents::AiAuditEvents::ClickHouseIngest).to receive(:insert)
        .with([having_attributes(event_name: 'ai_compliance_violation_detected')], slot_attempts: 1).and_return(1)
      expect(ClickHouse::WriteBuffer).not_to receive(:add)

      execute
    end

    it 'buffers the event instead of failing the job when every insert slot is taken', :aggregate_failures do
      expect(AuditEvents::AiAuditEvents::ClickHouseIngest).to receive(:insert)
        .and_raise(AuditEvents::AiAuditEvents::ClickHouseIngest::ThrottledError, 'insert slots taken')
      expect(ClickHouse::WriteBuffer).to receive(:add)
        .with('ai_audit_events', hash_including(event_name: 'ai_compliance_violation_detected')).and_call_original

      expect { execute }.not_to raise_error
    end
  end

  it 'writes nothing without violations' do
    expect(AuditEvents::AiAuditEvents::WriteService).not_to receive(:new)

    described_class.new([]).execute
  end

  context 'when the project has the control the event names' do
    before do
      create(:compliance_framework_project_setting, project: project,
        compliance_management_framework: control.compliance_requirement.framework)
      stub_licensed_features(project_level_compliance_violations_report: true)
    end

    it 'schedules detection for a pre-approved tool call, so the setup can schedule' do
      expect(ComplianceManagement::AiAuditEventViolationDetectionWorker).to receive(:perform_async).once

      AuditEvents::AiAuditEvents::WriteService.new([
        AuditEvents::AiAuditEvent.new(triggering_event.attributes.merge('cloud_event_id' => SecureRandom.uuid))
      ]).execute
    end

    it 'does not schedule violation detection for its own event' do
      expect(ComplianceManagement::AiAuditEventViolationDetectionWorker).not_to receive(:perform_async)

      execute
    end
  end
end
