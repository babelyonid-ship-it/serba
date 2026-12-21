# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Group.dependencyFirewall', :saas_dependency_firewall, feature_category: :dependency_firewall do
  include GraphqlHelpers
  using RSpec::Parameterized::TableSyntax

  let_it_be_with_reload(:group) { create(:group, :public) }
  let_it_be(:subgroup) { create(:group, :public, parent: group) }
  let_it_be(:owner) { create(:user, owner_of: group) }
  let_it_be(:developer) { create(:user, developer_of: group) }
  let_it_be(:guest) { create(:user, guest_of: group) }
  let_it_be(:subgroup_owner) { create(:user, owner_of: subgroup) }
  let_it_be(:non_member) { create(:user) }

  let(:current_user) { owner }
  let(:queried_group) { group }
  let(:query) do
    graphql_query_for(
      :group, { full_path: queried_group.full_path },
      'dependencyFirewall { status } userPermissions { enableDependencyFirewall }'
    )
  end

  subject(:request) { post_graphql(query, current_user: current_user) }

  before do
    stub_licensed_features(dependency_firewall: true)
  end

  def group_data(status:, can_enable:)
    {
      'dependencyFirewall' => status && { 'status' => status },
      'userPermissions' => { 'enableDependencyFirewall' => can_enable }
    }
  end

  context 'when the firewall is off' do
    where(:case_name, :current_user, :queried_group, :status, :can_enable) do
      'an Owner'                       | ref(:owner)          | ref(:group)    | 'OFF' | true
      'a Developer'                    | ref(:developer)      | ref(:group)    | 'OFF' | false
      'a Guest'                        | ref(:guest)          | ref(:group)    | nil   | false
      'a non-member of a public group' | ref(:non_member)     | ref(:group)    | nil   | false
      'a member of only a subgroup'    | ref(:subgroup_owner) | ref(:subgroup) | nil   | false
    end

    with_them do
      it 'returns the status and whether the user can turn the firewall on' do
        request

        expect(graphql_data_at(:group)).to eq(group_data(status: status, can_enable: can_enable))
      end
    end
  end

  context 'when the firewall is on' do
    before do
      group.namespace_settings.update!(dependency_firewall_enabled: true)
    end

    it 'returns the status, and the Owner keeps the permission' do
      request

      expect(graphql_data_at(:group)).to eq(group_data(status: 'ON', can_enable: true))
    end

    context 'when queried through a subgroup' do
      let(:queried_group) { subgroup }

      it 'returns the status of the top-level group and the permission on the subgroup' do
        request

        expect(graphql_data_at(:group)).to eq(group_data(status: 'ON', can_enable: false))
      end
    end
  end

  context 'when dependency_firewall_plg_entry is disabled' do
    before do
      stub_feature_flags(dependency_firewall_plg_entry: false)
    end

    it 'returns no firewall and no permission' do
      request

      expect(graphql_data_at(:group)).to eq(group_data(status: nil, can_enable: false))
    end
  end

  # mode_for will gain a credit check that this field must not reach:
  # https://gitlab.com/gitlab-org/gitlab/-/work_items/643045
  it 'does not resolve the enforcement mode', :aggregate_failures do
    expect(::Security::DependencyFirewall::Availability).not_to receive(:mode_for)
    expect(::Security::DependencyFirewall::Availability).not_to receive(:enforced_for?)

    request

    expect(graphql_data_at(:group, :dependency_firewall)).to eq('status' => 'OFF')
  end

  describe 'queries added by the field' do
    let_it_be(:other_group) { create(:group, :public, owners: owner) }
    let_it_be(:other_subgroup) { create(:group, :public, parent: group) }

    before do
      post_graphql(query, current_user: owner) # warm-up
    end

    def query_count(groups, fields)
      aliases = groups.map.with_index do |queried, index|
        "g#{index}: group(fullPath: \"#{queried.full_path}\") { #{fields} }"
      end

      ActiveRecord::QueryRecorder.new(skip_cached: false) do
        post_graphql("query { #{aliases.join(' ')} }", current_user: owner)
      end.count
    end

    def queries_added_for(*groups)
      query_count(groups, 'id dependencyFirewall { status }') - query_count(groups, 'id')
    end

    it 'adds at most 4 queries for one group' do
      expect(queries_added_for(group)).to be <= 4
    end

    it 'adds at most 3 queries for each further top-level group' do
      expect(queries_added_for(group, other_group) - queries_added_for(group)).to be <= 3
    end

    it 'adds at most 1 query for each further subgroup of the same top-level group' do
      expect(queries_added_for(group, subgroup, other_subgroup) - queries_added_for(group, subgroup)).to be <= 1
    end
  end

  context 'with a fine-grained personal access token' do
    let(:user) { owner }
    let(:boundary_object) { group }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      %i[read_group read_dependency_firewall]

    it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_group do
      let(:parent_data_path) { %i[group] }
      let(:field_data_path) { %i[group dependency_firewall] }
    end

    context 'when the token can read the status' do
      let(:pat) do
        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(group),
          permissions: %w[read_group read_dependency_firewall])
      end

      it 'returns the status', :aggregate_failures do
        request

        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:group, :dependency_firewall)).to eq('status' => 'OFF')
      end
    end

    context 'with a token for only the subgroup, which does not cover the top-level group that owns the status' do
      let(:queried_group) { subgroup }
      let(:pat) do
        create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(subgroup),
          permissions: %w[read_group read_dependency_firewall])
      end

      it 'returns the subgroup without the status', :aggregate_failures do
        request

        expect(graphql_errors).to be_nil
        expect(graphql_data_at(:group, :user_permissions)).to be_present
        expect(graphql_data_at(:group, :dependency_firewall)).to be_nil
      end
    end
  end
end
