# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::ScanResultPolicies::AddApproversBatch, feature_category: :security_policy_management do
  let_it_be(:member) { create(:user) }
  let_it_be(:non_member) { create(:user) }
  let_it_be(:group) { create(:group, :with_security_orchestration_policy_configuration) }
  let_it_be(:configuration) { group.security_orchestration_policy_configuration }
  let_it_be(:project) { create(:project, group: group) }
  let_it_be(:sibling_project) { create(:project, group: group) }
  let_it_be(:other_project) { create(:project) }

  let(:policies_yaml) do
    build(:orchestration_policy_yaml, approval_policy: [
      build(:approval_policy, actions: [
        { type: 'require_approval', approvals_required: 1, user_approvers_ids: [member.id] }
      ])
    ])
  end

  let(:projects) { Project.id_in([project.id, sibling_project.id, other_project.id]).with_group.to_a }
  let(:batch_project) { projects.find { |record| record.id == project.id } }
  let(:batch_sibling_project) { projects.find { |record| record.id == sibling_project.id } }
  let(:batch_other_project) { projects.find { |record| record.id == other_project.id } }
  let(:batch_configuration) { batch.configurations_for(batch_project).first }

  subject(:batch) { described_class.new(projects, [member.id, non_member.id]) }

  before_all do
    project.add_developer(member)
  end

  before do
    allow_next_instance_of(Repository) do |repository|
      allow(repository).to receive(:blob_data_at).and_return(policies_yaml)
    end

    allow_next_found_instance_of(Project) do |record|
      allow(record).to receive(:default_branch_or_main).and_return('master')
    end
  end

  describe '#configurations_for' do
    it 'returns the configurations of the project group chain only' do
      expect(batch.configurations_for(batch_project)).to contain_exactly(configuration)
      expect(batch.configurations_for(batch_other_project)).to be_empty
    end

    context 'when a project has its own policy configuration' do
      let_it_be(:own_project) { create(:project, :with_security_orchestration_policy_configuration, group: group) }
      let_it_be(:own_configuration) { own_project.security_orchestration_policy_configuration }

      let(:projects) { Project.id_in([project.id, own_project.id]).with_group.to_a }

      it 'returns it only for that project, next to the group configuration' do
        batch_own_project = projects.find { |record| record.id == own_project.id }

        expect(batch.configurations_for(batch_own_project)).to contain_exactly(configuration, own_configuration)
        expect(batch.configurations_for(batch_project)).to contain_exactly(configuration)
      end
    end

    context 'with a CSP group' do
      include_context 'with csp group configuration'

      it 'returns the CSP configuration for projects with and without a group', :aggregate_failures do
        expect(batch.configurations_for(batch_other_project))
          .to contain_exactly(csp_security_orchestration_policy_configuration)
        expect(batch.configurations_for(batch_project))
          .to contain_exactly(configuration, csp_security_orchestration_policy_configuration)
      end
    end

    context 'when the configuration is invalid' do
      let(:policies_yaml) { 'approval_policy: invalid' }

      it 'excludes it' do
        expect(batch.configurations_for(batch_project)).to be_empty
      end
    end
  end

  describe '#usernames_for' do
    it 'returns the added users who are members of the project' do
      expect(batch.usernames_for(batch_project)).to eq(member.id => member.username)
      expect(batch.usernames_for(batch_other_project)).to eq({})
    end
  end

  describe '#project_rules_for' do
    let_it_be(:rule) do
      create(:approval_project_rule, project: project, security_orchestration_policy_configuration: configuration,
        orchestration_policy_idx: 0, approval_policy_action_idx: 0)
    end

    let_it_be(:unreferenced_rule) do
      create(:approval_project_rule, project: project, security_orchestration_policy_configuration: configuration,
        orchestration_policy_idx: 1, approval_policy_action_idx: 0)
    end

    it 'returns rule ids by policy and action index, limited to policies naming the added users' do
      expect(batch.project_rules_for(batch_configuration, batch_project)).to eq([0, 0] => [rule.id])
      expect(batch.project_rules_for(batch_configuration, batch_other_project)).to eq({})
    end

    context 'when the policy names the user by username' do
      let(:policies_yaml) do
        build(:orchestration_policy_yaml, approval_policy: [
          build(:approval_policy, actions: [
            { type: 'require_approval', approvals_required: 1, user_approvers: [member.username] }
          ])
        ])
      end

      it 'matches the username of a member' do
        expect(batch.project_rules_for(batch_configuration, batch_project)).to eq([0, 0] => [rule.id])
      end
    end

    context 'when another policy names no added user' do
      let(:policies_yaml) do
        build(:orchestration_policy_yaml, approval_policy: [
          build(:approval_policy, actions: [
            { type: 'require_approval', approvals_required: 1, user_approvers_ids: [member.id] }
          ]),
          build(:approval_policy, actions: [
            { type: 'require_approval', approvals_required: 1, user_approvers_ids: [non_existing_record_id] }
          ])
        ])
      end

      it 'leaves out the rules of that policy' do
        expect(batch.project_rules_for(batch_configuration, batch_project)).to eq([0, 0] => [rule.id])
      end
    end
  end

  describe '#merge_request_rules_for' do
    let_it_be(:merge_request) { create(:merge_request, source_project: project, target_project: project) }
    let_it_be(:merged_merge_request) do
      create(:merge_request, source_project: project, target_project: project, source_branch: 'merged-branch')
    end

    let_it_be(:rule) do
      create(:approval_merge_request_rule, merge_request: merge_request,
        security_orchestration_policy_configuration: configuration, orchestration_policy_idx: 0,
        approval_policy_action_idx: 0)
    end

    let_it_be(:sibling_merge_request) do
      create(:merge_request, source_project: sibling_project, target_project: sibling_project)
    end

    let_it_be(:sibling_rule) do
      create(:approval_merge_request_rule, merge_request: sibling_merge_request,
        security_orchestration_policy_configuration: configuration, orchestration_policy_idx: 0,
        approval_policy_action_idx: 0)
    end

    let_it_be(:merged_rule) do
      create(:approval_merge_request_rule, merge_request: merged_merge_request,
        security_orchestration_policy_configuration: configuration, orchestration_policy_idx: 0,
        approval_policy_action_idx: 0)

      MergeRequest.where(id: merged_merge_request.id).update_all(state_id: MergeRequest.available_states[:merged])
    end

    it 'returns the rule ids of unmerged merge requests keyed by their target project' do
      expect(batch.merge_request_rules_for(batch_configuration, batch_project)).to eq([0, 0] => [rule.id])
      expect(batch.merge_request_rules_for(batch_configuration, batch_sibling_project))
        .to eq([0, 0] => [sibling_rule.id])
      expect(batch.merge_request_rules_for(batch_configuration, batch_other_project)).to eq({})
    end

    context 'when the policy names the user by username' do
      let(:policies_yaml) do
        build(:orchestration_policy_yaml, approval_policy: [
          build(:approval_policy, actions: [
            { type: 'require_approval', approvals_required: 1, user_approvers: [member.username] }
          ])
        ])
      end

      it 'matches the username of a member' do
        expect(batch.merge_request_rules_for(batch_configuration, batch_project)).to eq([0, 0] => [rule.id])
      end
    end
  end
end
