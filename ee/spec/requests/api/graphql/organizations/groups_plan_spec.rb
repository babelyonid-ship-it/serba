# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Organization groups plan', :saas, feature_category: :subscription_management do
  include GraphqlHelpers

  let_it_be(:organization) { create(:organization) }
  let_it_be(:organization_owner) { create(:organization_owner, organization: organization).user }
  let_it_be(:group_owner) { create(:user) }
  let_it_be(:group_developer) { create(:user) }

  let(:node_fields) { 'id plan { title isPaid }' }

  let(:query) do
    graphql_query_for(
      :organization,
      { id: organization.to_global_id.to_s },
      "groups(topLevelOnly: true) { nodes { #{node_fields} } }"
    )
  end

  def create_group_with_plan(plan)
    create(:group_with_plan, plan: plan, organization: organization).tap do |group|
      group.add_owner(group_owner)
      group.add_developer(group_developer)
    end
  end

  def plan_titles
    graphql_data_at(:organization, :groups, :nodes).map { |node| node.dig('plan', 'title') }
  end

  before do
    stub_ee_application_setting(should_check_namespace_plan: true)
  end

  shared_examples 'returns the plan field without additional queries per group' do |expected_titles|
    it 'returns the plan field without additional queries per group', :aggregate_failures, :use_sql_query_cache do
      create_group_with_plan(:ultimate_plan)
      post_graphql(query, current_user: current_user)

      control = ActiveRecord::QueryRecorder.new(skip_cached: false) { post_graphql(query, current_user: current_user) }

      expect(response).to have_gitlab_http_status(:ok)

      create_group_with_plan(:premium_plan)
      create_group_with_plan(:free_plan)

      expect { post_graphql(query, current_user: current_user) }.to issue_same_number_of_queries_as(control)
      expect(response).to have_gitlab_http_status(:ok)
      expect(plan_titles).to match_array(expected_titles)
    end
  end

  shared_examples 'does not preload member access levels' do
    it 'does not preload member access levels' do
      create_group_with_plan(:ultimate_plan)

      expect(Preloaders::UserMaxAccessLevelInGroupsPreloader).not_to receive(:new)

      post_graphql(query, current_user: current_user)
    end
  end

  context 'when the user is an Organization owner' do
    let(:current_user) { organization_owner }

    it_behaves_like 'returns the plan field without additional queries per group', %w[Ultimate Premium Free]
    it_behaves_like 'does not preload member access levels'
  end

  context 'when the user is an admin', :enable_admin_mode do
    let_it_be(:current_user) { create(:admin) }

    it_behaves_like 'returns the plan field without additional queries per group', %w[Ultimate Premium Free]
    it_behaves_like 'does not preload member access levels'
  end

  context 'when the user owns the groups but not the Organization' do
    let(:current_user) { group_owner }

    it_behaves_like 'returns the plan field without additional queries per group', %w[Ultimate Premium Free]
  end

  context 'when the user is a developer in the groups' do
    let(:current_user) { group_developer }

    it_behaves_like 'returns the plan field without additional queries per group', [nil, nil, nil]
  end

  context 'when the user is not signed in' do
    let(:current_user) { nil }

    it_behaves_like 'returns the plan field without additional queries per group', [nil, nil, nil]
    it_behaves_like 'does not preload member access levels'
  end

  context 'when preload_group_access_levels_by_hierarchy is disabled' do
    let(:current_user) { group_owner }

    before do
      stub_feature_flags(preload_group_access_levels_by_hierarchy: false)
    end

    it_behaves_like 'does not preload member access levels'
  end

  context 'when plan is not selected' do
    let(:current_user) { group_owner }
    let(:node_fields) { 'id' }

    it_behaves_like 'does not preload member access levels'
  end
end
