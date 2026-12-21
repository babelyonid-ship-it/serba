# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ComplianceManagement::AiAuditEventViolationDetectionWorker, feature_category: :compliance_management do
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

  let(:serialized_events) do
    [{
      'cloud_event_id' => SecureRandom.uuid,
      'event_name' => 'ai_tool_invoked',
      'author_id' => user.id,
      'project_id' => project.id,
      'workflow_id' => workflow.id,
      'created_at' => '2026-12-01T10:00:00.123456Z',
      'ip_address' => '127.0.0.1',
      'details' => { 'tool_name' => 'run_command', 'approval_source' => 'preapproved_config' }
    }]
  end

  before_all do
    create(:compliance_framework_project_setting, project: project, compliance_management_framework: framework)
  end

  before do
    stub_licensed_features(project_level_compliance_violations_report: true)
  end

  it_behaves_like 'an idempotent worker' do
    let(:job_args) { [project.id, serialized_events] }
  end

  describe 'worker attributes' do
    it 'is tagged as a ClickHouse worker' do
      expect(described_class.get_tags).to include(:clickhouse)
    end

    it 'does not include ClickHouseWorker, so paused jobs never park in SharedState', :aggregate_failures do
      expect(described_class).not_to respond_to(:register_click_house_worker?)
      expect(described_class.get_pause_control).to be_nil
    end

    it 'declares external dependencies, since violation events are inserted into ClickHouse' do
      expect(described_class.worker_has_external_dependencies?).to be(true)
    end
  end

  it 'creates one violation when run twice' do
    expect do
      2.times { described_class.new.perform(project.id, serialized_events) }
    end.to change { ComplianceManagement::Projects::ComplianceViolation.count }.by(1)
  end

  it 'calls the detection service' do
    expect_next_instance_of(ComplianceManagement::Projects::AiViolationDetectionService,
      project, serialized_events) do |service|
      expect(service).to receive(:execute)
    end

    described_class.new.perform(project.id, serialized_events)
  end

  it 'does nothing when the project does not exist' do
    expect(ComplianceManagement::Projects::AiViolationDetectionService).not_to receive(:new)

    described_class.new.perform(non_existing_record_id, serialized_events)
  end

  it 'does nothing without events' do
    expect(ComplianceManagement::Projects::AiViolationDetectionService).not_to receive(:new)

    described_class.new.perform(project.id, [])
  end
end
