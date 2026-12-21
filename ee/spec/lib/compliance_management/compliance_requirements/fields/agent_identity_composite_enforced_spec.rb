# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ComplianceManagement::ComplianceRequirements::Fields::AgentIdentityCompositeEnforced,
  feature_category: :compliance_management do
  describe '#value' do
    let_it_be(:agent_group) { create(:group) }
    let_it_be_with_reload(:agent_project) { create(:project, namespace: agent_group) }
    let_it_be(:other_project) { create(:project, namespace: agent_group) }

    subject(:result) { described_class.new(agent_project).value }

    before do
      stub_application_setting(instance_level_ai_beta_features_enabled: true)
      allow(::Ai::DuoWorkflow).to receive(:duo_agent_platform_available?).with(agent_group).and_return(true)
    end

    context 'when the project has no group' do
      let_it_be(:user) { create(:user, :with_namespace) }
      let_it_be(:user_project) { create(:project, namespace: user.namespace) }

      it 'returns not applicable' do
        expect(described_class.new(user_project).value).to eq(:not_applicable)
      end
    end

    context 'when the Agent Platform is unavailable for the group' do
      before do
        allow(::Ai::DuoWorkflow).to receive(:duo_agent_platform_available?).with(agent_group).and_return(false)
      end

      it 'returns not applicable' do
        expect(result).to eq(:not_applicable)
      end
    end

    context 'when no service account with composite identity is a member' do
      before_all do
        agent_project.add_developer(create(:user, :service_account))
        create(:composite_identity_service_account_for_project, project: other_project)
      end

      it 'returns not applicable' do
        expect(result).to eq(:not_applicable)
      end

      context 'with an active scheduled automation' do
        before do
          create(:ai_flow_trigger, :autonomous, project: agent_project)
        end

        it { is_expected.to be false }
      end
    end

    context 'when a service account with composite identity is a member' do
      before_all do
        create(:composite_identity_service_account_for_project, project: agent_project)
      end

      it { is_expected.to be true }

      context 'with an active trigger that a user starts' do
        before do
          create(:ai_flow_trigger, project: agent_project)
        end

        it { is_expected.to be true }
      end

      context 'with an active scheduled automation' do
        before do
          create(:ai_flow_trigger, :autonomous, project: agent_project)
        end

        it { is_expected.to be false }

        context 'when autonomous execution is disabled' do
          before do
            stub_feature_flags(autonomous_service_account_execution: false)
          end

          it { is_expected.to be true }
        end

        context 'when flow schedules are disabled' do
          before do
            stub_feature_flags(ai_flow_schedules: false)
          end

          it { is_expected.to be true }
        end

        context 'when experiment and beta features are turned off' do
          before do
            stub_application_setting(instance_level_ai_beta_features_enabled: false)
          end

          it { is_expected.to be true }
        end

        context 'when scheduled automations are turned off for the project' do
          before do
            agent_project.project_setting.update!(duo_scheduled_triggers_enabled: false)
          end

          it { is_expected.to be true }
        end

        context 'when flow execution is turned off for the project' do
          before do
            agent_project.project_setting.update!(duo_remote_flows_enabled: false)
          end

          it { is_expected.to be true }
        end
      end

      context 'with an active scheduled automation on another project' do
        before do
          create(:ai_flow_trigger, :autonomous, project: other_project)
        end

        it { is_expected.to be true }
      end

      context 'with an active security policy trigger' do
        before do
          create(:ai_flow_trigger, :autonomous, project: agent_project)
            .update_column(:event_types, [::Ai::FlowTrigger::EVENT_TYPES[:security_policy]])
        end

        it { is_expected.to be true }
      end

      context 'with an inactive scheduled automation' do
        before do
          create(:ai_flow_trigger, :autonomous, :inactive, project: agent_project)
        end

        it { is_expected.to be true }
      end
    end
  end
end
