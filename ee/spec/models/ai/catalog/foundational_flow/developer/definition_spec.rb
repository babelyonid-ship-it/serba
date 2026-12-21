# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::Catalog::FoundationalFlow::Developer::Definition, feature_category: :duo_agent_platform do
  subject(:flow) { Ai::Catalog::FoundationalFlow.developer_v1 }

  let_it_be(:user) { create(:user) }

  it 'grants the privileges its flow config needs, including run_command', :aggregate_failures do
    expect(flow.agent_privileges).to eq([
      ::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_WRITE_FILES,
      ::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_ONLY_GITLAB,
      ::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_WRITE_GITLAB,
      ::Ai::DuoWorkflows::Workflow::AgentPrivileges::RUN_COMMANDS,
      ::Ai::DuoWorkflows::Workflow::AgentPrivileges::USE_GIT
    ])
  end

  it 'requires only the privileges its own toolset binds' do
    expect(flow.required_agent_privileges).to eq([
      ::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_WRITE_FILES,
      ::Ai::DuoWorkflows::Workflow::AgentPrivileges::RUN_COMMANDS
    ])
  end

  it 'accepts a trigger goal' do
    expect(flow.accepts_trigger_goal).to be(true)
  end

  it 'can run on a schedule' do
    expect(flow.schedulable).to be(true)
  end

  it 'gives its sessions the owner\'s user memory' do
    expect(flow.user_memory).to be(true)
  end

  describe 'reads_inbox_for?' do
    let_it_be(:root_group) { create(:group) }
    let_it_be(:inbox_project) { create(:project, group: root_group) }

    subject(:reads_inbox) { flow.reads_inbox_for?(container: inbox_project, user: user) }

    before do
      stub_feature_flags(duo_developer_4_ci: false, duo_developer_continuable_sessions: false)
      stub_application_setting(instance_level_ai_beta_features_enabled: true)
    end

    it 'reads one goal on 3.x' do
      expect(reads_inbox).to be(false)
    end

    it 'reads the inbox when duo_developer_4_ci picks 4.x for the user' do
      stub_feature_flags(duo_developer_4_ci: user)

      expect(reads_inbox).to be(true)
    end

    it 'reads one goal, like the version resolver, when only the user has duo_developer_continuable_sessions',
      :aggregate_failures do
      stub_feature_flags(duo_developer_continuable_sessions: user)

      expect(flow.resolve_flow_version_for(container: inbox_project, user: user)[:flow_version]).to eq('^3.0.0')
      expect(reads_inbox).to be(false)
    end

    where(flag: %i[duo_developer_4_ci duo_developer_continuable_sessions])

    with_them do
      it 'reads the inbox when the flag picks 4.x for the top-level group' do
        stub_feature_flags(flag => root_group)

        expect(reads_inbox).to be(true)
      end

      it 'agrees with the version resolver' do
        stub_feature_flags(flag => root_group)

        expect(flow.resolve_flow_version_for(container: inbox_project, user: user)[:flow_version]).to eq('^4.0.0')
        expect(reads_inbox).to be(true)
      end
    end

    context 'without the beta opt-in' do
      using RSpec::Parameterized::TableSyntax

      before do
        stub_application_setting(instance_level_ai_beta_features_enabled: false)
      end

      where(:flag, :flow_version, :reads_the_inbox) do
        :duo_developer_continuable_sessions | '^3.0.0' | false
        :duo_developer_4_ci                 | '^4.0.0' | true
      end

      with_them do
        it 'picks the version and the inbox from duo_developer_4_ci alone', :aggregate_failures do
          stub_feature_flags(flag => root_group)

          expect(flow.resolve_flow_version_for(container: inbox_project, user: user)[:flow_version]).to eq(flow_version)
          expect(reads_inbox).to be(reads_the_inbox)
        end
      end
    end
  end

  describe 'resolve_closing_work_item_for' do
    let(:work_item) { build_stubbed(:work_item) }
    let(:workflow) { build_stubbed(:duo_workflows_workflow, work_item: work_item, trigger_event_type: :work_item) }

    it 'returns the work item that the work item goal asks the session to solve' do
      expect(flow.resolve_closing_work_item_for(workflow: workflow)).to eq(work_item)
    end

    it 'asks the work item goal, which decides for each event' do
      expect(Ai::Catalog::GoalTemplates::Developer::ImplementWorkItem)
        .to receive(:closing_work_item).with(workflow).and_return(nil)

      expect(flow.resolve_closing_work_item_for(workflow: workflow)).to be_nil
    end
  end

  describe 'resolve_flow_version_for' do
    subject(:resolved) { flow.resolve_flow_version_for(container: project, user: user) }

    let_it_be(:root_group) { create(:group) }
    let_it_be(:subgroup) { create(:group, parent: root_group) }
    let_it_be(:project) { create(:project, group: subgroup) }

    before do
      stub_feature_flags(duo_developer_4_ci: false, duo_developer_continuable_sessions: false)
    end

    it 'returns the flow own reference and version' do
      expect(resolved).to eq(
        flow_config_id: 'developer',
        flow_config_schema_version: 'v1',
        flow_version: '^3.0.0'
      )
    end

    context 'when the orbit killswitch is on' do
      before do
        user.user_preference.update!(orbit_settings: { 'enabled' => true })
      end

      it 'returns the flow own reference and version' do
        expect(resolved).to eq(
          flow_config_id: 'developer',
          flow_config_schema_version: 'v1',
          flow_version: '^3.0.0'
        )
      end
    end

    shared_examples 'a flag that resolves developer 4.0.0' do |flag|
      context 'when enabled for the top-level group of the container' do
        before do
          stub_feature_flags(flag => root_group)
        end

        it 'overrides the version to ^4.0.0' do
          expect(resolved[:flow_version]).to eq('^4.0.0')
        end
      end

      context 'when enabled only for the subgroup of the container' do
        before do
          stub_feature_flags(flag => subgroup)
        end

        it 'keeps ^3.0.0' do
          expect(resolved[:flow_version]).to eq('^3.0.0')
        end
      end

      context 'when the container is nil' do
        subject(:resolved) { flow.resolve_flow_version_for(container: nil, user: user) }

        before do
          stub_feature_flags(flag => root_group)
        end

        it 'keeps ^3.0.0 without raising' do
          expect(resolved[:flow_version]).to eq('^3.0.0')
        end
      end
    end

    context 'with duo_developer_4_ci' do
      it_behaves_like 'a flag that resolves developer 4.0.0', :duo_developer_4_ci

      context 'when enabled for the user' do
        before do
          stub_feature_flags(duo_developer_4_ci: user)
        end

        it 'overrides the version to ^4.0.0' do
          expect(resolved[:flow_version]).to eq('^4.0.0')
        end
      end
    end

    context 'with duo_developer_continuable_sessions' do
      before do
        stub_application_setting(instance_level_ai_beta_features_enabled: true)
      end

      it_behaves_like 'a flag that resolves developer 4.0.0', :duo_developer_continuable_sessions

      context 'when enabled for the user' do
        before do
          stub_feature_flags(duo_developer_continuable_sessions: user)
        end

        it 'keeps ^3.0.0, as the flag is checked for the root namespace only' do
          expect(resolved[:flow_version]).to eq('^3.0.0')
        end
      end
    end

    context 'when both duo_developer_4_ci and duo_developer_continuable_sessions are enabled' do
      before do
        stub_feature_flags(duo_developer_4_ci: user, duo_developer_continuable_sessions: root_group)
        stub_application_setting(instance_level_ai_beta_features_enabled: true)
      end

      it 'overrides the version to ^4.0.0' do
        expect(resolved[:flow_version]).to eq('^4.0.0')
      end
    end
  end

  describe '.chat_engine_flow_config' do
    it 'returns the coordinates of Developer 4.x' do
      expect(described_class.chat_engine_flow_config).to eq(
        flow_config_id: 'developer',
        flow_config_schema_version: 'v1',
        flow_version: '^4.0.0'
      )
    end
  end

  describe '.developer_flow?' do
    it 'is true for the developer reference' do
      expect(described_class.developer_flow?('developer/v1')).to be(true)
    end

    it 'is false for another flow' do
      expect(described_class.developer_flow?('software_development')).to be(false)
    end
  end

  describe '.continuable_sessions_enabled?' do
    using RSpec::Parameterized::TableSyntax

    let_it_be_with_reload(:root_group) { create(:group) }

    subject(:enabled) { described_class.continuable_sessions_enabled?(root_ancestor: root_group) }

    def set_opt_in(saas:, enabled:)
      stub_saas_features(gitlab_com_subscriptions: saas)

      if saas
        root_group.namespace_settings.update_column(:experiment_features_enabled, enabled)
        stub_application_setting(instance_level_ai_beta_features_enabled: !enabled)
      else
        root_group.namespace_settings.update_column(:experiment_features_enabled, !enabled)
        stub_application_setting(instance_level_ai_beta_features_enabled: enabled)
      end
    end

    where(:saas, :flag_on, :opt_in, :expected) do
      true  | true  | true  | true
      true  | true  | false | false
      true  | false | true  | false
      true  | false | false | false
      false | true  | true  | true
      false | true  | false | false
      false | false | true  | false
      false | false | false | false
    end

    with_them do
      before do
        stub_feature_flags(duo_developer_continuable_sessions: flag_on ? root_group : false)
        set_opt_in(saas: saas, enabled: opt_in)
      end

      it { is_expected.to be(expected) }
    end

    context 'when the flag is on only for another namespace' do
      before do
        stub_feature_flags(duo_developer_continuable_sessions: create(:group))
        set_opt_in(saas: false, enabled: true)
      end

      it { is_expected.to be(false) }
    end

    context 'when the flag is on for everyone and there is no root namespace to opt in' do
      before do
        stub_feature_flags(duo_developer_continuable_sessions: true)
        set_opt_in(saas: false, enabled: true)
      end

      it { expect(described_class.continuable_sessions_enabled?(root_ancestor: nil)).to be(false) }
    end
  end
end
