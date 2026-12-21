# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::FlowTriggers::AuthorizeAutonomousRunService, feature_category: :dap_triggers do
  include_context 'with scheduled triggers available'

  let_it_be_with_reload(:project) { create(:project, :in_group) }
  let_it_be(:dedicated_account) do
    create(:service_account, composite_identity_enforced: false, provisioned_by_project: project)
  end

  let_it_be(:item_consumer) { create(:ai_catalog_item_consumer, :child_item_consumer, project: project) }
  let_it_be(:flow_account) { item_consumer.active_service_account }

  # let!, not let_it_be: the beta gate is stubbed per example, so a scheduled trigger cannot be built in before_all.
  let!(:flow_trigger) do
    create(:ai_flow_trigger, :autonomous, project: project, ai_catalog_item_consumer: item_consumer,
      autonomous_service_account: dedicated_account)
  end

  let(:current_user) { nil }
  let(:parent_workflow) { nil }
  let(:excess_access_message) { described_class::EXCESS_ACCESS_MESSAGE }

  subject(:result) do
    described_class.new(
      project: project, flow_trigger: flow_trigger, current_user: current_user, parent_workflow: parent_workflow
    ).execute
  end

  def dedicated_level
    project.project_members.reset
    project.member(dedicated_account)&.access_level
  end

  before_all do
    project.add_developer(flow_account)
    project.add_developer(dedicated_account)
  end

  shared_examples 'refuses without touching the role' do |message, reason|
    it 'refuses the run', :aggregate_failures do
      expect(::Ai::FlowTriggers::SyncAutonomousServiceAccountRoleService).not_to receive(:new)

      expect(result).to be_error
      expect(result.message).to eq(message)
      expect(result.reason).to eq(reason)
    end
  end

  it { is_expected.to be_success }

  context 'when the trigger also fires on events a human starts' do
    before do
      flow_trigger.update_column(:event_types,
        [::Ai::FlowTrigger::EVENT_TYPES[:scheduled], ::Ai::FlowTrigger::EVENT_TYPES[:mention]])
    end

    it_behaves_like 'refuses without touching the role',
      'flow trigger does not support autonomous execution', :autonomous_trigger_source_not_permitted
  end

  context 'when a user is passed' do
    let(:current_user) { build_stubbed(:user) }

    it_behaves_like 'refuses without touching the role',
      'autonomous execution cannot act for a user', :autonomous_execution_with_user
  end

  context 'when a parent workflow is passed' do
    let(:parent_workflow) { build_stubbed(:duo_workflows_workflow) }

    it_behaves_like 'refuses without touching the role',
      'autonomous execution cannot act for a user', :autonomous_execution_with_user
  end

  describe 'reconciling the dedicated account role' do
    it 'follows the flow account down and authorizes the run' do
      project.member(flow_account).update!(access_level: Gitlab::Access::REPORTER)

      expect { expect(result).to be_success }
        .to change { dedicated_level }.from(Gitlab::Access::DEVELOPER).to(Gitlab::Access::REPORTER)
    end

    it 'demotes an account someone raised to Owner ahead of the eligibility check, then authorizes the run' do
      project.member(dedicated_account).update!(access_level: Gitlab::Access::OWNER)

      expect { expect(result).to be_success }
        .to change { dedicated_level }.from(Gitlab::Access::OWNER).to(Gitlab::Access::DEVELOPER)
    end

    context 'when keeping up with the flow would mean granting access' do
      it 'does not promote the account, and authorizes the run' do
        project.member(flow_account).update!(access_level: Gitlab::Access::MAINTAINER)

        expect { expect(result).to be_success }.not_to change { dedicated_level }
      end

      it 'does not re-add a lost membership, and the eligibility check refuses the run', :aggregate_failures do
        project.member(dedicated_account).destroy!

        expect(result).to be_error
        expect(result.message).to eq('Service account must be a member of the target project')
        expect(result.reason).to be_nil
        expect(dedicated_level).to be_nil
      end
    end

    context 'when the role cannot be reconciled' do
      before do
        allow_next_instance_of(::Ai::FlowTriggers::SyncAutonomousServiceAccountRoleService) do |service|
          allow(service).to receive(:execute).and_return(
            ServiceResponse.error(message: 'membership refused', reason: :validation_error,
              payload: { excess_access: excess_access })
          )
        end
      end

      context 'and the account would keep more access than the flow' do
        let(:excess_access) { true }

        it 'refuses the run instead of acting over-privileged', :aggregate_failures do
          expect(result).to be_error
          expect(result.message).to eq(excess_access_message)
          expect(result.reason).to eq(:excess_service_account_access)
        end
      end

      context 'and the account would simply be short of access' do
        let(:excess_access) { false }

        it { is_expected.to be_success }
      end
    end

    context 'when the account inherits a higher role from an ancestor group' do
      before do
        project.group.add_member(dedicated_account, Gitlab::Access::MAINTAINER)
      end

      it 'refuses the run even though the project row matches the flow', :aggregate_failures do
        expect(dedicated_level).to eq(Gitlab::Access::DEVELOPER)
        expect(result.reason).to eq(:excess_service_account_access)
      end

      it 'refuses the run when the account holds no project row at all' do
        project.member(dedicated_account).destroy!

        expect(result.reason).to eq(:excess_service_account_access)
      end

      it 'authorizes the run when the inherited role does not exceed the flow' do
        project.member(flow_account).update!(access_level: Gitlab::Access::MAINTAINER)

        expect(result).to be_success
      end
    end

    context 'when a shared group grants the account higher access' do
      let_it_be(:shared_group) { create(:group) }

      before do
        shared_group.add_member(dedicated_account, Gitlab::Access::MAINTAINER)
        create(:project_group_link, project: project, group: shared_group, group_access: Gitlab::Access::MAINTAINER)
      end

      it 'refuses the run' do
        expect(result.reason).to eq(:excess_service_account_access)
      end
    end

    context 'when the flow account has left the project entirely' do
      before do
        project.member(flow_account).destroy!
      end

      it 'refuses the run rather than acting on access the flow no longer has' do
        expect(result.reason).to eq(:excess_service_account_access)
      end

      it 'leaves the membership alone rather than guessing at a role' do
        expect { result }.not_to change { dedicated_level }
      end

      context 'and the dedicated account is not a member either' do
        before do
          project.member(dedicated_account).destroy!
        end

        it 'refuses the run as ineligible, not for excess access, as nothing is over-privileged', :aggregate_failures do
          expect(result).to be_error
          expect(result.message).to eq('Service account must be a member of the target project')
        end
      end
    end

    context 'when the trigger holds no dedicated account' do
      before do
        flow_trigger.update_column(:autonomous_service_account_id, nil)
      end

      it 'has no role to reconcile' do
        expect(::Ai::FlowTriggers::SyncAutonomousServiceAccountRoleService).not_to receive(:new)

        result
      end
    end
  end

  describe 'third-party flows' do
    before do
      allow(flow_trigger.ai_catalog_item_consumer.item).to receive(:third_party_flow?).and_return(true)
      allow(Ability).to receive(:allowed?).and_call_original
      allow(Ability).to receive(:allowed?)
        .with(dedicated_account, :execute_ai_catalog_item, anything).and_return(permitted)
    end

    context 'when the account may not execute the catalog item' do
      let(:permitted) { false }

      it 'refuses the run', :aggregate_failures do
        expect(result).to be_error
        expect(result.message).to eq('service account not permitted to execute external agent')
      end
    end

    context 'when the account may execute the catalog item' do
      let(:permitted) { true }

      it { is_expected.to be_success }
    end
  end
end
