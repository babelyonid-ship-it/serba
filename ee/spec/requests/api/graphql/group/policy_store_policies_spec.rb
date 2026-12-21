# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Group policyStore policies', feature_category: :security_policy_management do
  include GraphqlHelpers
  include_context 'with policy store service authorization'
  include_context 'with policy store group containers'

  let_it_be(:group_developer) { create(:user, developer_of: group) }

  let_it_be(:policy) { create(:govern_policy, namespace: group) }
  let_it_be(:organization_policy) { create(:govern_policy, :without_namespace, organization: organization) }
  let_it_be(:other_group_policy) { create(:govern_policy, namespace: other_group) }

  let(:current_user) { group_owner }
  let(:arguments) { {} }

  let(:query) do
    <<~QUERY
      query groupPolicyStorePolicies($fullPath: ID!, $ids: [String!], $lifecycleState: GovernPolicyLifecycleStateFilter) {
        group(fullPath: $fullPath) {
          policyStore {
            policies(ids: $ids, lifecycleState: $lifecycleState) {
              nodes { id name namespaceId }
            }
          }
        }
      }
    QUERY
  end

  subject(:request) do
    post_graphql(query, current_user: current_user, variables: { fullPath: group.full_path }.merge(arguments))
  end

  def policy_store
    graphql_data.dig('group', 'policyStore')
  end

  def policies
    policy_store&.dig('policies', 'nodes')
  end

  it "returns the group's own and inherited organization-wide policies, but not a sibling group's" do
    request

    expect(policies).to contain_exactly(
      { 'id' => policy.id.to_s, 'name' => policy.name, 'namespaceId' => group.id },
      { 'id' => organization_policy.id.to_s, 'name' => organization_policy.name, 'namespaceId' => nil }
    )
  end

  context 'with the source of each policy' do
    let(:query) do
      <<~QUERY
        query groupPolicyStorePolicies($fullPath: ID!) {
          group(fullPath: $fullPath) {
            policyStore {
              policies { nodes { id inherited group { fullPath } } }
            }
          }
        }
      QUERY
    end

    it 'marks organization-wide policies as inherited and names the group of its own' do
      request

      expect(policies).to contain_exactly(
        { 'id' => policy.id.to_s, 'inherited' => false, 'group' => { 'fullPath' => group.full_path } },
        { 'id' => organization_policy.id.to_s, 'inherited' => true, 'group' => nil }
      )
    end

    it 'avoids N+1 queries for the group' do
      group_id_query = query.sub('group { fullPath }', 'group { id }')
      run_query = -> do
        post_graphql(group_id_query, current_user: current_user, variables: { fullPath: group.full_path })
      end
      run_query.call

      control = ActiveRecord::QueryRecorder.new { run_query.call }

      create(:govern_policy, namespace: create(:group, parent: group, organization: organization))

      # GroupType authorizes each group with a query of its own.
      expect { run_query.call }.not_to exceed_query_limit(control).with_threshold(1)
    end
  end

  context 'when the group is a subgroup' do
    let_it_be(:subgroup) { create(:group, parent: group, organization: organization) }

    let(:query) do
      <<~QUERY
        query groupPolicyStorePolicies($fullPath: ID!) {
          group(fullPath: $fullPath) {
            policyStore { policies { nodes { id inherited } } }
          }
        }
      QUERY
    end

    it "lists its parent group's and the organization-wide policies as inherited" do
      post_graphql(query, current_user: group_owner, variables: { fullPath: subgroup.full_path })

      expect(policies).to contain_exactly(
        { 'id' => policy.id.to_s, 'inherited' => true },
        { 'id' => organization_policy.id.to_s, 'inherited' => true }
      )
    end

    context 'when its owner can read the parent group' do
      let(:query) do
        <<~QUERY
          query groupPolicyStorePolicies($fullPath: ID!) {
            group(fullPath: $fullPath) {
              policyStore { policies { nodes { id namespaceId } } }
            }
          }
        QUERY
      end

      it "returns the parent group's id on its inherited policy" do
        post_graphql(query, current_user: group_owner, variables: { fullPath: subgroup.full_path })

        expect(policies).to contain_exactly(
          { 'id' => policy.id.to_s, 'namespaceId' => group.id },
          { 'id' => organization_policy.id.to_s, 'namespaceId' => nil }
        )
      end
    end

    context 'when its owner is not a member of the private parent group' do
      let_it_be(:private_group) do
        create(:group, :private, organization: organization).tap do |private_parent|
          private_parent.namespace_settings.update!(policy_store_experiment_enabled: true)
        end
      end

      let_it_be(:private_subgroup) { create(:group, :private, parent: private_group, organization: organization) }
      let_it_be(:subgroup_owner) { create(:user, owner_of: private_subgroup) }
      let_it_be(:private_group_policy) { create(:govern_policy, namespace: private_group) }

      let(:query) do
        <<~QUERY
          query groupPolicyStorePolicies($fullPath: ID!) {
            group(fullPath: $fullPath) {
              policyStore { policies { nodes { id inherited namespaceId group { fullPath } } } }
            }
          }
        QUERY
      end

      it "lists the parent group's policy without identifying the parent group" do
        post_graphql(query, current_user: subgroup_owner, variables: { fullPath: private_subgroup.full_path })

        expect(policies).to contain_exactly(
          { 'id' => private_group_policy.id.to_s, 'inherited' => true, 'namespaceId' => nil, 'group' => nil },
          { 'id' => organization_policy.id.to_s, 'inherited' => true, 'namespaceId' => nil, 'group' => nil }
        )
      end
    end
  end

  context 'with ids' do
    let(:arguments) { { ids: [policy, organization_policy, other_group_policy].map { |p| p.id.to_s } } }

    it 'returns only the requested policies the group can read' do
      request

      expect(policies).to contain_exactly(
        a_hash_including('id' => policy.id.to_s), a_hash_including('id' => organization_policy.id.to_s)
      )
    end
  end

  context 'with a disabled policy' do
    let_it_be(:disabled_policy) { create(:govern_policy, namespace: group, lifecycle_state: :disabled) }

    it 'leaves it out by default' do
      request

      expect(policies.pluck('id')).to contain_exactly(policy.id.to_s, organization_policy.id.to_s)
    end

    context 'when lifecycleState is ALL' do
      let(:arguments) { { lifecycleState: 'ALL' } }

      it 'returns it alongside the active policies' do
        request

        expect(policies.pluck('id'))
          .to contain_exactly(policy.id.to_s, organization_policy.id.to_s, disabled_policy.id.to_s)
      end
    end

    context 'when lifecycleState is ALL and combined with ids, as the detail page asks' do
      let(:arguments) { { lifecycleState: 'ALL', ids: [disabled_policy.id.to_s] } }

      it 'returns it' do
        request

        expect(policies.pluck('id')).to contain_exactly(disabled_policy.id.to_s)
      end
    end
  end

  context 'when the user is a group member without the owner role' do
    let(:current_user) { group_developer }

    it 'returns null policies while the catalogs stay reachable' do
      request

      expect(policy_store).to be_present
      expect(policy_store['policies']).to be_nil
      expect_graphql_errors_to_be_empty
    end
  end

  context 'when the user owns a sibling group in the same organization' do
    let(:current_user) { create(:user, owner_of: other_group) }

    it 'returns null policies' do
      request

      expect(policies).to be_nil
      expect_graphql_errors_to_be_empty
    end
  end

  describe 'granular token permissions' do
    let(:user) { create(:user, organization: organization, owner_of: group) }
    let(:request) do
      post_graphql(query, variables: { fullPath: group.full_path }, token: { personal_access_token: pat })
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_group, :read_govern_policy] do
      let(:boundary_object) { group }
    end

    def granular_token(boundary_object, permissions)
      assignables = permissions.map do |permission|
        ::Authz::PermissionGroups::Assignable.for_permission(permission).min_by(&:name).name
      end

      create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(boundary_object), permissions: assignables.uniq)
    end

    context 'with a token scoped to the group' do
      let(:pat) { granular_token(group, [:read_group, :read_govern_policy]) }

      it "returns the group's own and inherited policies" do
        request

        expect(policies).to contain_exactly(
          a_hash_including('id' => policy.id.to_s), a_hash_including('id' => organization_policy.id.to_s)
        )
      end
    end

    context 'with a token scoped to the group reading the source of its policies' do
      let(:pat) { granular_token(group, [:read_group, :read_govern_policy]) }
      let(:query) do
        <<~QUERY
          query groupPolicyStorePolicies($fullPath: ID!) {
            group(fullPath: $fullPath) {
              policyStore { policies { nodes { id group { fullPath } } } }
            }
          }
        QUERY
      end

      it 'returns the group the policy belongs to' do
        request

        expect(policies).to include({ 'id' => policy.id.to_s, 'group' => { 'fullPath' => group.full_path } })
      end
    end

    context 'with a token scoped to the group that cannot read policies' do
      let(:pat) { granular_token(group, [:read_group]) }

      it 'returns null policies' do
        request

        expect(policy_store).to be_present
        expect(policy_store['policies']).to be_nil
      end
    end

    context 'with a token scoped to the instance' do
      let(:pat) { granular_token(:instance, [:read_group, :read_govern_policy]) }

      it 'returns null policies, because the group being read is the boundary' do
        request

        expect(policy_store['policies']).to be_nil
      end
    end
  end
end
