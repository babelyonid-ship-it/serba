# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::CheckSessionLimitService, feature_category: :duo_agent_platform do
  let_it_be(:project) { create(:project) }

  subject(:response) do
    described_class.new(
      check: :create, root_namespace_id: project.root_ancestor.id, workflow_definition: 'developer/v1',
      workflow_id: 42
    ).execute
  end

  before do
    stub_application_setting(duo_agent_platform_concurrent_sessions_limit: 1)
    create(:duo_workflows_workflow, :running, project: project, user: create(:user))
  end

  it 'refuses a session over the limit', :aggregate_failures do
    expect(response).to be_error
    expect(response.reason).to eq(:instance_concurrent_session_limit)
  end

  context 'when the instance is under the limit' do
    before do
      stub_application_setting(duo_agent_platform_concurrent_sessions_limit: 2)
    end

    it 'lets the session through' do
      expect(response).to be_success
    end
  end

  context 'when the limit is 0' do
    before do
      stub_application_setting(duo_agent_platform_concurrent_sessions_limit: 0)
    end

    it 'lets the session through' do
      expect(response).to be_success
    end
  end

  context 'when the duo_agent_platform_concurrent_sessions_limit feature flag is disabled' do
    before do
      stub_feature_flags(duo_agent_platform_concurrent_sessions_limit: false)
    end

    it 'logs that the session would have been refused and lets it through', :aggregate_failures do
      expect(Gitlab::AppLogger).to receive(:info).with(hash_including('enforced' => false)).and_call_original

      expect(response).to be_success
    end
  end

  context 'when the count times out' do
    let(:error) { ActiveRecord::QueryCanceled.new('canceling statement due to statement timeout') }

    before do
      allow(::Gitlab::Database::LoadBalancing::SessionMap.current(::Ai::DuoWorkflows::Workflow.load_balancer))
        .to receive(:use_primary).and_raise(error)
    end

    it 'reports the error and lets the session through', :aggregate_failures do
      expect(Gitlab::ErrorTracking).to receive(:track_exception).with(error)

      expect(response).to be_success
    end
  end

  context 'with an unknown check' do
    it 'raises an error for retry, which is logged without a check' do
      expect do
        described_class.new(check: :retry, root_namespace_id: project.root_ancestor.id, workflow_definition: 'x')
      end.to raise_error(ArgumentError, 'Unknown check: retry')
    end
  end

  describe '.counted?' do
    it 'counts the same sessions as Workflow.counted_for_concurrency' do
      sessions = [
        create(:duo_workflows_workflow, project: project),
        create(:duo_workflows_workflow, project: project, execution_mode: :background),
        create(:duo_workflows_workflow, project: project, execution_mode: :client),
        create(:duo_workflows_workflow, project: project, workflow_definition: 'chat'),
        create(:duo_workflows_workflow, project: project, workflow_definition: 'analytics_agent/v1',
          execution_mode: :background),
        create(:duo_workflows_workflow, project: project, workflow_definition: 'analytics_agent/v1',
          execution_mode: :client)
      ]

      expect(sessions.select { |session| described_class.counted?(session) })
        .to match_array(Ai::DuoWorkflows::Workflow.id_in(sessions).counted_for_concurrency)
    end
  end
end
