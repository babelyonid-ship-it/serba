# frozen_string_literal: true

require 'spec_helper'

RSpec.describe AuditEvents::AiAuditEvents::ComplianceViolationScheduler, feature_category: :compliance_management do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:user) { create(:user) }
  let_it_be(:workflow) { create(:duo_workflows_workflow, project: project, user: user) }
  let_it_be(:framework) { create(:compliance_framework, namespace: group) }
  let_it_be(:requirement) { create(:compliance_requirement, namespace: group, framework: framework) }
  let_it_be(:control) do
    create(:compliance_requirements_control, compliance_requirement: requirement,
      name: 'delete_tools_require_approval',
      expression: { operator: '=', field: 'delete_tools_require_approval', value: true }.to_json)
  end

  let(:worker) { ComplianceManagement::AiAuditEventViolationDetectionWorker }
  let(:created_at) { Time.utc(2026, 12, 1, 10, 0, 0, 123456) }
  let(:details) do
    { 'tool_name' => 'run_command', 'approval_source' => 'preapproved_config', 'tool_args' => { 'a' => 1 } }
  end

  # A session the GitLab CLI synced only has candidates that GitLab classified at ingest.
  let(:deleting_shell_call_details) do
    { 'tool_name' => 'Bash', 'approval_source' => 'preapproved_config', 'destructive_command' => true }
  end

  let(:attributes) do
    {
      cloud_event_id: SecureRandom.uuid,
      event_name: 'ai_tool_invoked',
      created_at: created_at,
      author_id: user.id,
      project_id: project.id,
      workflow_id: workflow.id,
      ip_address: '127.0.0.1',
      details: details
    }
  end

  let(:audit_event) { AuditEvents::AiAuditEvent.new(attributes) }

  subject(:execute) { described_class.new([audit_event]).execute }

  before_all do
    create(:compliance_framework_project_setting, project: project, compliance_management_framework: framework)
  end

  before do
    stub_licensed_features(project_level_compliance_violations_report: true)
  end

  def session_lookups(&block)
    ActiveRecord::QueryRecorder.new(&block).log.grep(/FROM "ai_governance_sessions"/)
  end

  def looked_up_session_ids(sql)
    sql[/"id" IN \(([^)]*)\)/, 1].split(',').map { |id| Integer(id.strip) }
  end

  it 'schedules detection with the event fields detectors need' do
    expect(worker).to receive(:perform_async).with(project.id, [{
      'cloud_event_id' => audit_event.cloud_event_id,
      'event_name' => 'ai_tool_invoked',
      'author_id' => user.id,
      'project_id' => project.id,
      'workflow_id' => workflow.id,
      'ai_governance_session_id' => nil,
      'created_at' => '2026-12-01T10:00:00.123456Z',
      'ip_address' => '127.0.0.1',
      'details' => { 'tool_name' => 'run_command', 'approval_source' => 'preapproved_config' }
    }]) do |_project_id, serialized_events|
      expect(serialized_events).to param_containing_valid_native_json_types
    end

    execute
  end

  context 'when the event has no IP address' do
    let(:attributes) { super().merge(ip_address: nil) }

    it 'schedules detection without one' do
      expect(worker).to receive(:perform_async).with(project.id, [hash_including('ip_address' => nil)])

      execute
    end
  end

  context 'when the call was made under a composite identity' do
    let(:details) do
      super().merge('human_author_id' => user.id, 'human_author_name' => user.name,
        'human_author_username' => user.username)
    end

    it 'passes on the person behind it, for the violation event' do
      expect(worker).to receive(:perform_async).with(project.id, [hash_including(
        'details' => {
          'tool_name' => 'run_command', 'approval_source' => 'preapproved_config',
          'human_author_id' => user.id, 'human_author_name' => user.name, 'human_author_username' => user.username
        }
      )])

      execute
    end
  end

  it 'schedules the Duo workflow event of a mixed batch and counts the event of an untrusted session' do
    other_session = create(:ai_governance_session, :external, namespace: group, project: project, user: user)
    other_event = AuditEvents::AiAuditEvent.new(attributes.merge(
      cloud_event_id: SecureRandom.uuid, workflow_id: nil, ai_governance_session_id: other_session.id,
      details: deleting_shell_call_details
    ))

    expect(described_class::SKIPPED_COUNTER).to receive(:increment).with({ reason: :session_source_not_trusted }, 1)
    expect(worker).to receive(:perform_async)
      .with(project.id, [hash_including('cloud_event_id' => audit_event.cloud_event_id)])

    described_class.new([audit_event, other_event]).execute
  end

  it 'looks no session up for Duo workflow events' do
    expect(worker).to receive(:perform_async)

    expect(session_lookups { execute }).to be_empty
  end

  context 'with a batch across projects' do
    let_it_be(:other_group) { create(:group) }
    let_it_be(:other_project) { create(:project, group: other_group) }
    let_it_be(:glab_session) do
      create(:ai_governance_session, :external, namespace: group, project: project, user: user,
        source: :claude_code_glab)
    end

    let_it_be(:untrusted_session) do
      create(:ai_governance_session, :external, namespace: group, project: project, user: user)
    end

    let_it_be(:dual_key_session) do
      create(:ai_governance_session, :external, namespace: group, project: project, user: user)
    end

    let_it_be(:gated_off_session) do
      create(:ai_governance_session, :external, namespace: other_group, project: other_project, user: user,
        source: :claude_code_glab)
    end

    let(:glab_event) { session_event(glab_session) }
    let(:untrusted_event) { session_event(untrusted_session) }
    let(:dual_key_event) { session_event(dual_key_session, workflow_id: workflow.id) }
    let(:gated_off_event) { session_event(gated_off_session, project_id: other_project.id) }
    let(:batch) { [audit_event, glab_event, untrusted_event, dual_key_event, gated_off_event] }

    before do
      stub_feature_flags(ai_compliance_violation_detection: group)
      allow(described_class::SKIPPED_COUNTER).to receive(:increment)
    end

    def session_event(session, overrides = {})
      AuditEvents::AiAuditEvent.new(attributes.merge(
        cloud_event_id: SecureRandom.uuid, workflow_id: nil, ai_governance_session_id: session.id,
        details: deleting_shell_call_details, **overrides
      ))
    end

    it 'looks up only the sessions of the projects that pass the gates, once', :aggregate_failures do
      allow(worker).to receive(:perform_async)

      lookups = session_lookups { described_class.new(batch).execute }

      expect(lookups.size).to eq(1)
      expect(looked_up_session_ids(lookups.first)).to contain_exactly(glab_session.id, untrusted_session.id)
    end

    it 'schedules the workflow, dual-key and trusted session events and counts each skip once',
      :aggregate_failures do
      expect(worker).to receive(:perform_async).with(project.id, match_array([
        hash_including('cloud_event_id' => audit_event.cloud_event_id),
        hash_including('cloud_event_id' => glab_event.cloud_event_id),
        hash_including('cloud_event_id' => dual_key_event.cloud_event_id)
      ])).once
      expect(worker).not_to receive(:perform_async).with(other_project.id, anything)

      described_class.new(batch).execute

      expect(described_class::SKIPPED_COUNTER).to have_received(:increment).with({ reason: :feature_flag_disabled }, 1)
      expect(described_class::SKIPPED_COUNTER).to have_received(:increment)
        .with({ reason: :session_source_not_trusted }, 1)
      expect(described_class::SKIPPED_COUNTER).to have_received(:increment).twice
    end

    it 'treats a session id with no row as untrusted' do
      expect(worker).not_to receive(:perform_async)

      described_class.new([session_event(glab_session, ai_governance_session_id: non_existing_record_id)]).execute

      expect(described_class::SKIPPED_COUNTER).to have_received(:increment)
        .with({ reason: :session_source_not_trusted }, 1)
    end
  end

  it 'schedules one job per project' do
    other_event = AuditEvents::AiAuditEvent.new(attributes.merge(cloud_event_id: SecureRandom.uuid))

    expect(worker).to receive(:perform_async).with(project.id, an_object_having_attributes(size: 2)).once

    described_class.new([audit_event, other_event]).execute
  end

  it 'counts the scheduled events' do
    expect(described_class::SCHEDULED_COUNTER).to receive(:increment).with({}, 1)

    execute
  end

  shared_examples 'does not schedule detection' do
    it 'does not schedule detection' do
      expect(worker).not_to receive(:perform_async)

      execute
    end
  end

  context 'when a person approved the call' do
    let(:details) { { 'tool_name' => 'run_command', 'approval_source' => 'user_explicit' } }

    it_behaves_like 'does not schedule detection'
  end

  context 'when the call has no approval source' do
    let(:details) { { 'tool_name' => 'run_command' } }

    it_behaves_like 'does not schedule detection'
  end

  context 'when the event type has no compliance controls' do
    let(:attributes) { super().merge(event_name: 'ai_tool_response_received') }

    it_behaves_like 'does not schedule detection'
  end

  context 'when the event type has no audit event type definition' do
    let(:attributes) { super().merge(event_name: 'ai_event_without_a_type_definition') }

    it_behaves_like 'does not schedule detection'
  end

  context 'when the call is in a session the GitLab CLI synced' do
    let_it_be(:session) do
      create(:ai_governance_session, :external, namespace: group, project: project, user: user,
        source: :claude_code_glab)
    end

    let(:attributes) { super().merge(workflow_id: nil, ai_governance_session_id: session.id) }
    let(:details) { deleting_shell_call_details }

    it 'schedules detection keyed by the session' do
      expect(worker).to receive(:perform_async).with(project.id, [hash_including(
        'workflow_id' => nil,
        'ai_governance_session_id' => session.id,
        'details' => deleting_shell_call_details
      )])

      execute
    end

    context 'when the session is not one the GitLab CLI created' do
      where(source: %i[claude_code_compliance_api mcp])

      with_them do
        let(:other_session) do
          create(:ai_governance_session, :external, namespace: group, project: project, user: user, source: source)
        end

        let(:attributes) { super().merge(ai_governance_session_id: other_session.id) }

        it_behaves_like 'does not schedule detection'

        it 'counts the skip' do
          expect(described_class::SKIPPED_COUNTER).to receive(:increment)
            .with({ reason: :session_source_not_trusted }, 1)

          execute
        end
      end
    end

    it 'looks the sessions up once for the batch' do
      other_event = AuditEvents::AiAuditEvent.new(attributes.merge(cloud_event_id: SecureRandom.uuid))
      expect(worker).to receive(:perform_async).with(project.id, an_object_having_attributes(size: 2)).once

      expect(session_lookups { described_class.new([audit_event, other_event]).execute }.size).to eq(1)
    end

    context 'when it is a shell call whose command GitLab classified when it ingested it' do
      let(:details) do
        { 'tool_name' => 'Bash', 'approval_source' => 'preapproved_config', 'destructive_command' => true }
      end

      it 'schedules detection with the classification' do
        expect(worker).to receive(:perform_async)
          .with(project.id, [hash_including('ai_governance_session_id' => session.id, 'details' => details)])

        execute
      end

      context 'when the command deletes nothing' do
        let(:details) { super().merge('destructive_command' => false) }

        it_behaves_like 'does not schedule detection'
      end
    end

    context 'when the session is not in a project' do
      let(:attributes) { super().merge(project_id: nil, namespace_id: group.id) }

      it_behaves_like 'does not schedule detection'
    end
  end

  context 'when the event has neither a workflow nor an AI governance session' do
    let(:attributes) { super().merge(workflow_id: nil, ai_governance_session_id: nil) }

    it_behaves_like 'does not schedule detection'
  end

  context 'when the event is not project-scoped' do
    let(:attributes) { super().merge(project_id: nil, namespace_id: group.id) }

    it_behaves_like 'does not schedule detection'
  end

  context 'when the event id is not a UUID' do
    let(:attributes) { super().merge(cloud_event_id: 'not-a-uuid') }

    it_behaves_like 'does not schedule detection'
  end

  context 'when the project does not exist' do
    let(:attributes) { super().merge(project_id: non_existing_record_id) }

    it_behaves_like 'does not schedule detection'

    it 'counts the skip' do
      expect(described_class::SKIPPED_COUNTER).to receive(:increment).with({ reason: :project_not_found }, 1)

      execute
    end
  end

  context 'when the feature flag is disabled' do
    before do
      stub_feature_flags(ai_compliance_violation_detection: false)
    end

    it_behaves_like 'does not schedule detection'

    it 'counts the skip' do
      expect(described_class::SKIPPED_COUNTER).to receive(:increment).with({ reason: :feature_flag_disabled }, 1)

      execute
    end

    it 'runs no queries beyond looking up the project and its root namespace' do
      recorder = ActiveRecord::QueryRecorder.new { execute }

      expect(recorder.count).to be <= 2
    end

    context 'for a call in a session the GitLab CLI synced' do
      let_it_be(:session) do
        create(:ai_governance_session, :external, namespace: group, project: project, user: user,
          source: :claude_code_glab)
      end

      let(:attributes) { super().merge(workflow_id: nil, ai_governance_session_id: session.id) }

      it 'does not look the session up' do
        expect(worker).not_to receive(:perform_async)

        expect(session_lookups { execute }).to be_empty
      end
    end
  end

  context 'when the project is not licensed for the violations report' do
    before do
      stub_licensed_features(project_level_compliance_violations_report: false)
    end

    it_behaves_like 'does not schedule detection'

    it 'counts the skip' do
      expect(described_class::SKIPPED_COUNTER).to receive(:increment).with({ reason: :unlicensed }, 1)

      execute
    end
  end

  context 'when no framework of the project has the control' do
    let_it_be(:other_project) { create(:project, group: group) }

    let(:attributes) { super().merge(project_id: other_project.id) }

    it 'schedules detection without querying the controls, which the retrying job checks' do
      expect(ComplianceManagement::ComplianceFramework::ComplianceRequirementsControl)
        .not_to receive(:grouped_by_project)
      expect(worker).to receive(:perform_async).with(other_project.id, anything)

      execute
    end
  end
end
