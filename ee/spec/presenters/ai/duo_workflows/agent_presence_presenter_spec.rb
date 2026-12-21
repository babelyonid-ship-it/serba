# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::AgentPresencePresenter, feature_category: :duo_agent_platform do
  let(:project) { build_stubbed(:project) }
  let(:user) { build_stubbed(:user) }
  let(:workflow) { build_stubbed(:duo_workflows_workflow, project: project, user: user) }

  subject(:presenter) { described_class.new(workflow) }

  describe '#session_id' do
    it 'returns the workflow id' do
      expect(presenter.session_id).to eq(workflow.id)
    end
  end

  describe '#session_web_path' do
    it 'returns the session page path in the project the session belongs to' do
      expect(presenter.session_web_path).to eq("/#{project.full_path}/-/automate/agent-sessions/#{workflow.id}")
    end

    context 'when the session belongs to a group' do
      let(:group) { build_stubbed(:group) }
      let(:workflow) { build_stubbed(:duo_workflows_workflow, project: nil, namespace: group, user: user) }

      it 'returns the session page path in the group' do
        expect(presenter.session_web_path).to eq("/groups/#{group.full_path}/-/automate/agent-sessions/#{workflow.id}")
      end
    end
  end

  describe '#agent_catalog_web_path' do
    it 'is nil when the workflow has no catalog item' do
      expect(presenter.agent_catalog_web_path).to be_nil
    end

    context 'when the workflow runs a catalog agent' do
      let(:item) { build_stubbed(:ai_catalog_item, :agent) }
      let(:item_version) { build_stubbed(:ai_catalog_item_version, item: item) }
      let(:workflow) { build_stubbed(:duo_workflows_workflow, ai_catalog_item_version: item_version) }

      it 'returns the catalog page path of the agent' do
        expect(presenter.agent_catalog_web_path).to eq("/explore/ai-catalog/agents/#{item.id}")
      end
    end
  end

  describe 'agent attribution for the viewer' do
    let(:item) { build_stubbed(:ai_catalog_item, :agent, name: 'Developer Agent') }
    let(:item_version) { build_stubbed(:ai_catalog_item_version, item: item) }
    let(:workflow) do
      build_stubbed(:duo_workflows_workflow, project: project, user: user, ai_catalog_item_version: item_version)
    end

    let(:viewer) { build_stubbed(:user) }

    subject(:presenter) { described_class.new(workflow, current_user: viewer) }

    shared_examples 'shows the agent' do
      it 'returns the agent name and catalog path', :aggregate_failures do
        expect(presenter.agent_name).to eq('Developer Agent')
        expect(presenter.agent_catalog_web_path).to eq("/explore/ai-catalog/agents/#{item.id}")
      end
    end

    shared_examples 'hides the agent' do
      it 'returns no agent name or catalog path', :aggregate_failures do
        expect(presenter.agent_name).to be_nil
        expect(presenter.agent_catalog_web_path).to be_nil
      end
    end

    it_behaves_like 'shows the agent'

    context 'when the viewer is signed out' do
      let(:viewer) { nil }

      it_behaves_like 'shows the agent'
    end

    context 'when the Public visibility level is restricted' do
      before do
        stub_application_setting(restricted_visibility_levels: [Gitlab::VisibilityLevel::PUBLIC])
      end

      it_behaves_like 'shows the agent'

      context 'when the viewer is signed out' do
        let(:viewer) { nil }

        it_behaves_like 'hides the agent'
      end
    end
  end
end
