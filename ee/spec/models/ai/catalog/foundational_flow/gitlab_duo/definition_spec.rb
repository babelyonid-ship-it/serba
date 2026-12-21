# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::FoundationalFlow::GitlabDuo::Definition, feature_category: :duo_agent_platform do
  subject(:flow) { Ai::Catalog::FoundationalFlow.gitlab_duo_v1 }

  it 'is a valid foundational flow' do
    expect(flow).to be_valid
  end

  # A comment has nowhere to show a tool approval.
  it 'can read, change GitLab and start flows, all pre-approved', :aggregate_failures do
    everything = [
      ::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_ONLY_GITLAB,
      ::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_WRITE_GITLAB,
      ::Ai::DuoWorkflows::Workflow::AgentPrivileges::START_FLOWS
    ]

    expect(flow.agent_privileges).to match_array(everything)
    expect(flow.pre_approved_agent_privileges).to match_array(everything)
  end

  it 'uses the agentic chat model setting' do
    expect(flow.ai_feature).to eq('duo_agent_platform_agentic_chat')
  end

  it 'answers mentions with the GitLab Duo goal template' do
    expect(flow.goal_templates).to eq(::Ai::Catalog::GoalTemplates::GitlabDuo)
  end

  it 'runs on Workhorse as the mentioning user', :aggregate_failures do
    expect(flow.coding_environment).to eq('none')
    expect(flow.requires_enablement).to be(false)
    expect(::Ai::DuoWorkflows::ExecuteRunService.runtime_for('gitlab_duo/v1')).to eq(:workhorse)
  end

  it 'does not force internal mention replies' do
    expect(flow.force_internal_mention_replies).to be(false)
  end

  describe '#resolve_flow_version_for' do
    it "runs the Slack assistant's stable config" do
      expect(flow.resolve_flow_version_for(container: build_stubbed(:group), user: build_stubbed(:user))).to eq(
        flow_config_id: 'slack_assistant',
        flow_config_schema_version: 'v1',
        flow_version: '^1.0.0'
      )
    end
  end

  describe '#available_for?' do
    let(:group) { build_stubbed(:group) }

    before do
      stub_saas_features(gitlab_com_subscriptions: true)
    end

    it 'is gated by gitlab_duo_mention_flow', :aggregate_failures do
      stub_feature_flags(gitlab_duo_mention_flow: group)
      expect(flow.available_for?(group)).to be(true)

      stub_feature_flags(gitlab_duo_mention_flow: false)
      expect(flow.available_for?(group)).to be(false)
    end
  end
end
