# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Namespace.policyStore', feature_category: :security_policy_management do
  include GraphqlHelpers
  include_context 'with policy store service authorization'
  include_context 'with policy store group containers'

  let_it_be(:subgroup) { create(:group, :private, parent: group, organization: organization) }
  let_it_be(:project) { create(:project, :private, group: subgroup, organization: organization) }
  let_it_be(:developer) { create(:user, developer_of: [group, other_group]) }
  let_it_be(:reporter) { create(:user, reporter_of: group) }

  let_it_be(:group_policy) { create(:govern_policy, namespace: group) }
  let_it_be(:subgroup_policy) { create(:govern_policy, namespace: subgroup) }

  let(:current_user) { developer }

  let(:policy_store_fields) do
    <<~FIELDS
      policyStore {
        triggers { id }
        policies { nodes { id } }
      }
    FIELDS
  end

  def namespace_query(full_path)
    <<~GQL
      { namespace(fullPath: "#{full_path}") { #{policy_store_fields} } }
    GQL
  end

  def namespace_policy_store(full_path, user: current_user)
    post_graphql(namespace_query(full_path), current_user: user)

    graphql_data_at(:namespace, :policy_store)
  end

  def container_policy_store(type, full_path, user: current_user)
    post_graphql(<<~GQL, current_user: user)
      { #{type}(fullPath: "#{full_path}") { #{policy_store_fields} } }
    GQL

    graphql_data_at(type, :policy_store)
  end

  def policy_ids(policy_store)
    policy_store.dig('policies', 'nodes').pluck('id').map(&:to_i)
  end

  describe 'on a group' do
    it 'returns the same policy store as Group.policyStore for a developer', :aggregate_failures do
      expected = container_policy_store(:group, group.full_path)

      result = namespace_policy_store(group.full_path)

      expect(graphql_errors).to be_nil
      expect(result).to eq(expected)
      expect(result['triggers']).to be_present
    end

    # Group-level read_govern_policy starts at Owner, so the policies list is compared for one.
    it 'returns the same policies as Group.policyStore for a user who can read them', :aggregate_failures do
      expected = container_policy_store(:group, group.full_path, user: group_owner)

      result = namespace_policy_store(group.full_path, user: group_owner)

      expect(graphql_errors).to be_nil
      expect(result).to eq(expected)
      expect(policy_ids(result)).to include(group_policy.id)
    end

    it 'returns the same policy store as Group.policyStore for a subgroup', :aggregate_failures do
      expected = container_policy_store(:group, subgroup.full_path, user: group_owner)

      result = namespace_policy_store(subgroup.full_path, user: group_owner)

      expect(graphql_errors).to be_nil
      expect(result).to eq(expected)
      expect(policy_ids(result)).to include(subgroup_policy.id)
    end

    it 'returns only the policies that apply to the subgroup, not those of a sibling subgroup' do
      sibling_subgroup = create(:group, :private, parent: group, organization: organization)
      sibling_policy = create(:govern_policy, namespace: sibling_subgroup)

      result = namespace_policy_store(subgroup.full_path, user: group_owner)

      expect(policy_ids(result)).to include(subgroup_policy.id).and exclude(sibling_policy.id)
    end
  end

  describe 'on a project namespace' do
    it 'returns the same policy store as Project.policyStore', :aggregate_failures do
      expected = container_policy_store(:project, project.full_path)

      result = namespace_policy_store(project.full_path)

      expect(graphql_errors).to be_nil
      expect(result).to eq(expected)
      expect(policy_ids(result)).to include(group_policy.id, subgroup_policy.id)
    end
  end

  context 'when security_policies_v2 is enabled for one root group actor only' do
    let_it_be(:other_project) { create(:project, group: other_group, organization: organization) }

    before do
      stub_feature_flags(security_policies_v2: group)
    end

    it 'returns the policy store for the group and a project in it', :aggregate_failures do
      expect(namespace_policy_store(group.full_path)).to be_present
      expect(namespace_policy_store(project.full_path)).to be_present
    end

    it 'returns null for a group and a project in another hierarchy', :aggregate_failures do
      expect(namespace_policy_store(other_group.full_path)).to be_nil
      expect(graphql_errors).to be_nil
      expect(graphql_data_at(:namespace)).to be_present

      expect(namespace_policy_store(other_project.full_path)).to be_nil
      expect(graphql_data_at(:namespace)).to be_present
    end
  end

  context 'with a personal namespace' do
    let_it_be(:personal_user) { create(:user, :with_namespace, organization: organization) }
    let_it_be(:personal_project) { create(:project, namespace: personal_user.namespace) }

    let(:current_user) { personal_user }

    it 'returns null policyStore for the personal namespace, without an error', :aggregate_failures do
      expect(namespace_policy_store(personal_user.namespace.full_path)).to be_nil
      expect(graphql_errors).to be_nil
      expect(graphql_data_at(:namespace)).to be_present
    end

    it 'returns null policyStore for a project in the personal namespace, without an error', :aggregate_failures do
      expect(namespace_policy_store(personal_project.full_path)).to be_nil
      expect(graphql_errors).to be_nil
      expect(graphql_data_at(:namespace)).to be_present
    end
  end

  describe 'experiment gates' do
    using RSpec::Parameterized::TableSyntax

    where(:gate, :path) do
      :licensed_feature      | :group
      :licensed_feature      | :project
      :application_setting   | :group
      :application_setting   | :project
      :root_group_opt_in     | :group
      :root_group_opt_in     | :project
      :feature_flag          | :group
      :feature_flag          | :project
    end

    with_them do
      let(:full_path) { path == :group ? group.full_path : project.full_path }

      before do
        case gate
        when :licensed_feature then stub_licensed_features(security_orchestration_policies: false)
        when :application_setting then stub_application_setting(policy_store_experiment_enabled: false)
        when :root_group_opt_in
          ::NamespaceSetting.find_by!(namespace_id: group.id).update!(policy_store_experiment_enabled: false)
        when :feature_flag then stub_feature_flags(security_policies_v2: false)
        end
      end

      it 'returns null policyStore, without an error', :aggregate_failures do
        expect(namespace_policy_store(full_path)).to be_nil
        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:namespace)).to be_present
      end
    end
  end

  context 'when the user cannot read the namespace' do
    let_it_be(:outsider) { create(:user) }

    where(:path) { [:group, :project] }

    with_them do
      let(:full_path) { path == :group ? subgroup.full_path : project.full_path }

      it 'returns a null namespace and no policy store data', :aggregate_failures do
        post_graphql(namespace_query(full_path), current_user: outsider)

        expect(graphql_data_at(:namespace)).to be_nil
      end
    end
  end

  context 'when the user is a reporter of the group' do
    let(:current_user) { reporter }

    it 'returns the policy store with null policies, matching Group.policyStore', :aggregate_failures do
      expected = container_policy_store(:group, group.full_path)

      result = namespace_policy_store(group.full_path)

      expect(result).to eq(expected)
      expect(result).to be_present
      expect(result['triggers']).to be_present
      expect(result['policies']).to be_nil
    end
  end

  it 'can be resolved for only one namespace per request', :aggregate_failures do
    post_graphql(<<~GQL, current_user: current_user)
      {
        first: namespace(fullPath: "#{group.full_path}") { #{policy_store_fields} }
        second: namespace(fullPath: "#{project.full_path}") { #{policy_store_fields} }
      }
    GQL

    expect_graphql_errors_to_include('"policyStore" field can be requested only for 1 Namespace(s) at a time.')
    expect(graphql_data_at(:first, :policy_store)).to be_present
    expect(graphql_data_at(:second, :policy_store)).to be_nil
  end

  context 'when the project moves to a group that has not opted in' do
    let_it_be(:opted_out_group) { create(:group, organization: organization, owners: developer) }
    let_it_be_with_reload(:moving_project) do
      create(:project, group: subgroup, organization: organization, owners: developer)
    end

    it "follows the project's current group", :aggregate_failures do
      expect(namespace_policy_store(moving_project.full_path)).to be_present

      ::Projects::TransferService.new(moving_project, developer).execute(opted_out_group)
      moving_project.reload

      expect(moving_project.namespace).to eq(opted_out_group)
      expect(namespace_policy_store(moving_project.full_path)).to be_nil
      expect(graphql_data_at(:namespace)).to be_present
    end
  end

  describe 'granular token permissions' do
    let(:user) { create(:user, organization: organization, developer_of: project) }
    let(:boundary_object) { project }
    let(:request) do
      post_graphql(namespace_query(project.full_path), token: { personal_access_token: pat })
    end

    it_behaves_like 'authorizing granular token permissions for GraphQL', [:read_namespace, :read_govern_policy]

    context 'with a token scoped to the project' do
      # A group Owner can read the group's policies, so only the project boundary can hide them.
      let(:user) { create(:user, organization: organization, owner_of: group) }
      let(:pat) do
        assignables = [:read_namespace, :read_govern_policy].map do |permission|
          ::Authz::PermissionGroups::Assignable.for_permission(permission).min_by(&:name).name
        end

        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(project), permissions: assignables.uniq)
      end

      it "returns the project's policy store" do
        request

        expect(policy_ids(graphql_data_at(:namespace, :policy_store))).to include(group_policy.id)
      end

      it "cannot read a public group's policies" do
        post_graphql(namespace_query(group.full_path), token: { personal_access_token: pat })

        expect(graphql_data_at(:namespace, :policy_store, :policies)).to be_nil
      end

      context 'with a private group outside the boundary' do
        let_it_be(:private_group) { create(:group, :private, organization: organization) }
        let_it_be(:private_group_owner) do
          create(:user, organization: organization, developer_of: [group, project], owner_of: private_group)
        end

        let(:user) { private_group_owner }

        before_all do
          ::NamespaceSetting.find_by!(namespace_id: private_group.id).update!(policy_store_experiment_enabled: true)
        end

        it "cannot read the group's policy store" do
          post_graphql(namespace_query(private_group.full_path), token: { personal_access_token: pat })

          expect(graphql_data_at(:namespace, :policy_store)).to be_nil
        end
      end
    end
  end
end
