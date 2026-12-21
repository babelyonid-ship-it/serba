# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.namespace.securityPolicyLimits', feature_category: :security_policy_management do
  include GraphqlHelpers
  using RSpec::Parameterized::TableSyntax

  let_it_be(:group) { create(:group, :private) }
  let_it_be(:subgroup) { create(:group, :private, parent: group) }
  let_it_be(:project) { create(:project, :private, group: group) }
  let_it_be(:subgroup_project) { create(:project, :private, group: subgroup) }
  let_it_be(:policy_management_project) { create(:project, :repository, group: group) }

  let_it_be(:unconfigured_group) { create(:group, :private) }
  let_it_be(:unconfigured_project) { create(:project, :private, group: unconfigured_group) }

  let_it_be(:user) { create(:user, :with_namespace, developer_of: [group, unconfigured_group]) }
  let_it_be(:commit) { create(:commit, committed_date: Time.zone.now) }

  let_it_be(:project_policy_configuration) do
    create(:security_orchestration_policy_configuration,
      project: project, security_policy_management_project: policy_management_project)
  end

  let_it_be(:group_policy_configuration) do
    create(:security_orchestration_policy_configuration, :namespace,
      namespace: group, security_policy_management_project: policy_management_project)
  end

  let(:approval_action) do
    { type: 'require_approval', approvals_required: 1, group_approvers_ids: [group.id], role_approvers: %w[developer] }
  end

  let(:policy_yaml) do
    build(:orchestration_policy_yaml,
      scan_execution_policy: [build(:scan_execution_policy)],
      approval_policy: [build(:approval_policy, actions: [approval_action])],
      pipeline_execution_policy: [build(:pipeline_execution_policy)],
      vulnerability_management_policy: [build(:vulnerability_management_policy)])
  end

  let(:limits_fields) do
    <<~FIELDS
      scanExecution { maxAllowed maxActiveReached maxActions maxSchedules }
      approval { maxAllowed maxActiveReached }
      pipelineExecution { maxAllowed maxActiveReached }
      vulnerabilityManagement { maxAllowed maxActiveReached }
    FIELDS
  end

  let(:query) do
    <<~QUERY
      query($fullPath: ID!) {
        namespace(fullPath: $fullPath) {
          name
          securityPolicyLimits { #{limits_fields} }
        }
      }
    QUERY
  end

  let(:current_user) { user }
  let(:full_path) { group.full_path }
  let(:limits) { graphql_data_at(:namespace, :securityPolicyLimits) }

  let(:helper) { Class.new { include EE::SecurityOrchestrationHelper }.new }

  before do
    stub_licensed_features(security_orchestration_policies: true)
    allow_next_instance_of(Repository) do |repository|
      allow(repository).to receive_messages(blob_data_at: policy_yaml, last_commit_for_path: commit)
    end
  end

  def post_query
    post_graphql(query, current_user: current_user, variables: { fullPath: full_path })
  end

  def helper_limits(container)
    {
      'scanExecution' => {
        'maxAllowed' => helper.scan_execution_policies_per_configuration_limit(container),
        'maxActiveReached' => helper.max_active_scan_execution_policies_reached?(container),
        'maxActions' => helper.max_scan_execution_policy_actions,
        'maxSchedules' => helper.max_scan_execution_policy_schedules
      },
      'approval' => {
        'maxAllowed' => helper.scan_result_policies_limit,
        'maxActiveReached' => helper.max_active_scan_result_policies_reached?(container)
      },
      'pipelineExecution' => {
        'maxAllowed' => helper.pipeline_execution_policies_per_configuration_limit(container),
        'maxActiveReached' => helper.max_active_pipeline_execution_policies_reached?(container)
      },
      'vulnerabilityManagement' => {
        'maxAllowed' => helper.vulnerability_management_policies_limit(container),
        'maxActiveReached' => helper.max_active_vulnerability_management_policies_reached?(container)
      }
    }
  end

  describe 'parity with EE::SecurityOrchestrationHelper' do
    before do
      stub_application_setting(
        scan_execution_policies_per_configuration_limit: 1,
        scan_execution_policies_action_limit: 3,
        scan_execution_policies_schedule_limit: 2
      )
    end

    shared_examples 'returning the helper values' do
      it 'returns every limit the helper computes for the same container', :aggregate_failures do
        post_query

        expect_graphql_errors_to_be_empty
        # A fresh load avoids a Repository memoized on the let_it_be record before the stub.
        expect(limits).to eq(helper_limits(container.class.find(container.id)))
      end
    end

    context 'for a group with a security policy project' do
      let(:full_path) { group.full_path }
      let(:container) { group }

      it_behaves_like 'returning the helper values'

      it 'reports a reached limit' do
        post_query

        expect(limits.dig('scanExecution', 'maxActiveReached')).to be(true)
      end
    end

    context 'for a project with a security policy project' do
      let(:full_path) { project.full_path }
      let(:container) { project }

      it_behaves_like 'returning the helper values'
    end

    context 'for a group without a security policy project' do
      let(:full_path) { unconfigured_group.full_path }
      let(:container) { unconfigured_group }

      it_behaves_like 'returning the helper values'
    end

    context 'for a project without a security policy project' do
      let(:full_path) { unconfigured_project.full_path }
      let(:container) { unconfigured_project }

      it_behaves_like 'returning the helper values'
    end
  end

  context 'when the namespace is a project namespace' do
    let(:full_path) { project.full_path }

    before do
      stub_application_setting(scan_execution_policies_per_configuration_limit: 1)
    end

    it 'returns the limits of the project configuration', :aggregate_failures do
      expect(project.project_namespace.security_orchestration_policy_configuration).to be_nil

      post_query

      expect_graphql_errors_to_be_empty
      expect(limits.dig('scanExecution', 'maxActiveReached')).to be(true)
    end
  end

  describe 'maxActiveReached' do
    let(:types) { %w[scanExecution approval pipelineExecution vulnerabilityManagement] }

    where(:type, :setting) do
      :scanExecution           | :scan_execution_policies_per_configuration_limit
      :approval                | :security_approval_policies_limit
      :pipelineExecution       | :pipeline_execution_policies_per_configuration_limit
      :vulnerabilityManagement | :vulnerability_management_policies_per_configuration_limit
    end

    with_them do
      before do
        stub_application_setting(setting => 1)
      end

      it 'is true only for the type whose limit is reached', :aggregate_failures do
        post_query

        expect_graphql_errors_to_be_empty
        expect(limits.dig(type.to_s, 'maxAllowed')).to eq(1)
        expect(limits.dig(type.to_s, 'maxActiveReached')).to be(true)

        (types - [type.to_s]).each do |other_type|
          expect(limits.dig(other_type, 'maxActiveReached')).to be(false)
        end
      end

      context 'when the only policy of the type is disabled' do
        let(:policy_yaml) do
          build(:orchestration_policy_yaml,
            scan_execution_policy: [build(:scan_execution_policy, enabled: false)],
            approval_policy: [build(:approval_policy, enabled: false, actions: [approval_action])],
            pipeline_execution_policy: [build(:pipeline_execution_policy, enabled: false)],
            vulnerability_management_policy: [build(:vulnerability_management_policy, enabled: false)])
        end

        it 'does not count the disabled policy' do
          post_query

          expect(limits.dig(type.to_s, 'maxActiveReached')).to be(false)
        end
      end
    end
  end

  context 'when the root namespace sets its own per-configuration limit' do
    before do
      NamespaceSetting.find_by!(namespace_id: group.id).update!(
        scan_execution_policies_per_configuration_limit: 2,
        pipeline_execution_policies_per_configuration_limit: 3,
        approval_policies_per_configuration_limit: 1
      )
    end

    where(:container_name) { %i[subgroup subgroup_project] }

    with_them do
      let(:full_path) { public_send(container_name).full_path }

      it 'reports the root namespace limit as maxAllowed', :aggregate_failures do
        post_query

        expect_graphql_errors_to_be_empty
        expect(limits.dig('scanExecution', 'maxAllowed')).to eq(2)
        expect(limits.dig('pipelineExecution', 'maxAllowed')).to eq(3)
        expect(limits.dig('approval', 'maxAllowed')).to eq(1)
      end
    end
  end

  context 'when the namespace has no security policy configuration' do
    let(:full_path) { unconfigured_group.full_path }

    it 'returns the configured limits and no reached limit', :aggregate_failures do
      post_query

      expect_graphql_errors_to_be_empty
      expect(limits).to eq(
        'scanExecution' => {
          'maxAllowed' => ::Gitlab::CurrentSettings.scan_execution_policies_per_configuration_limit,
          'maxActiveReached' => false,
          'maxActions' => ::Gitlab::CurrentSettings.scan_execution_policies_action_limit,
          'maxSchedules' => ::Gitlab::CurrentSettings.scan_execution_policies_schedule_limit
        },
        'approval' => {
          'maxAllowed' => ::Gitlab::CurrentSettings.security_approval_policies_limit,
          'maxActiveReached' => false
        },
        'pipelineExecution' => {
          'maxAllowed' => ::Gitlab::CurrentSettings.pipeline_execution_policies_per_configuration_limit,
          'maxActiveReached' => false
        },
        'vulnerabilityManagement' => {
          'maxAllowed' => ::Gitlab::CurrentSettings.vulnerability_management_policies_per_configuration_limit,
          'maxActiveReached' => false
        }
      )
    end
  end

  context 'when the policy project has no policy.yml' do
    let(:policy_yaml) { nil }

    before do
      stub_application_setting(
        scan_execution_policies_per_configuration_limit: 1,
        security_approval_policies_limit: 1,
        pipeline_execution_policies_per_configuration_limit: 1,
        vulnerability_management_policies_per_configuration_limit: 1
      )
    end

    it 'counts no active policies', :aggregate_failures do
      post_query

      expect_graphql_errors_to_be_empty
      expect(limits.values.pluck('maxActiveReached')).to all(be(false))
    end
  end

  context 'when only one policy type is requested' do
    let(:limits_fields) { 'approval { maxActiveReached }' }

    it 'reads only the policies of that type', :aggregate_failures do
      expect_next_found_instance_of(Security::OrchestrationPolicyConfiguration) do |configuration|
        expect(configuration).to receive(:active_scan_result_policies).and_call_original
        expect(configuration).not_to receive(:active_scan_execution_policies)
        expect(configuration).not_to receive(:active_pipeline_execution_policies)
        expect(configuration).not_to receive(:active_vulnerability_management_policies)
      end

      post_query

      expect_graphql_errors_to_be_empty
      expect(limits).to eq('approval' => { 'maxActiveReached' => false })
    end
  end

  describe 'authorization' do
    shared_examples 'returning no limits' do
      it 'returns the namespace with null limits and no error', :aggregate_failures do
        post_query

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:namespace, :name)).to be_present
        expect(limits).to be_nil
      end
    end

    context 'when the user is a reporter of the group' do
      let_it_be(:current_user) { create(:user, reporter_of: group) }
      let(:full_path) { group.full_path }

      it_behaves_like 'returning no limits'
    end

    context 'when the user is a reporter of the project' do
      let_it_be(:current_user) { create(:user, reporter_of: project) }
      let(:full_path) { project.full_path }

      it_behaves_like 'returning no limits'
    end

    context 'when the security_orchestration_policies feature is not licensed' do
      before do
        stub_licensed_features(security_orchestration_policies: false)
      end

      where(:container_name) { %i[group project] }

      with_them do
        let(:full_path) { public_send(container_name).full_path }

        it_behaves_like 'returning no limits'
      end
    end

    context 'when the namespace is a personal namespace' do
      let(:full_path) { user.namespace.full_path }

      it_behaves_like 'returning no limits'
    end

    context 'when the user cannot read the namespace' do
      let_it_be(:current_user) { create(:user) }

      it 'returns a null namespace' do
        post_query

        expect(graphql_data_at(:namespace)).to be_nil
      end
    end
  end

  context 'when the field is requested for two namespaces in one query' do
    let(:query) do
      <<~QUERY
        query($fullPath: ID!, $otherFullPath: ID!) {
          first: namespace(fullPath: $fullPath) { securityPolicyLimits { approval { maxAllowed } } }
          second: namespace(fullPath: $otherFullPath) { securityPolicyLimits { approval { maxAllowed } } }
        }
      QUERY
    end

    it 'returns the first and a FieldCallCount error for the second', :aggregate_failures do
      post_graphql(query, current_user: current_user,
        variables: { fullPath: group.full_path, otherFullPath: project.full_path })

      expect(graphql_data_at(:first, :securityPolicyLimits, :approval, :maxAllowed)).to be_present
      expect(graphql_errors).to contain_exactly(
        a_hash_including(
          'message' => '"securityPolicyLimits" field can be requested only for 1 Namespace(s) at a time.',
          'path' => %w[second securityPolicyLimits]
        )
      )
    end
  end

  describe 'fine-grained personal access tokens' do
    let(:limits_fields) { 'approval { maxAllowed }' }

    let(:request) do
      post_graphql(query, token: { personal_access_token: pat }, variables: { fullPath: boundary_object.full_path })
    end

    let(:parent_data_path) { [:namespace, :name] }
    let(:field_data_path) { [:namespace, :securityPolicyLimits] }
    let(:skipped_data_path) { [:namespace, :securityPolicyLimits, :approval, :maxAllowed] }

    context 'for a group' do
      let(:boundary_object) { group }

      it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_namespace, :read_security_policy]

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_namespace, :read_security_policy]

      it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_namespace
    end

    context 'for a project, read through its project namespace' do
      let(:boundary_object) { project }

      it_behaves_like 'authorizing granular token permissions for GraphQL with a skipped child type',
        [:read_namespace, :read_security_policy]

      it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_namespace
    end
  end
end
