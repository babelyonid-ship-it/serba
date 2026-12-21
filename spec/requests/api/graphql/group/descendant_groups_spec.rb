# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'getting descendant groups', feature_category: :groups_and_projects do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, :public) }

  let(:query) do
    graphql_query_for('group', { 'fullPath' => group.full_path }, <<~QUERY)
      descendantGroups {
        nodes {
          id
          name
          description
          fullPath
          visibility
          parent { id name #{parent_fields} }
        }
        pageInfo { endCursor hasNextPage }
      }
    QUERY
  end

  # @note Each new subgroup gets its own parent, so a parent preload that is
  #   missing shows up as one extra query per parent.
  def create_subgroup_with_parent
    create(:group, :public, parent: create(:group, :public, parent: group))
  end

  # One field per example, so a field that reads the route or details
  # without being in the preload list can't pass because another field
  # preloaded them.
  where(:parent_fields) do
    %w[fullPath fullName webUrl webPath description descriptionHtml]
  end

  with_them do
    it 'does not execute N+1 queries for the parent group', :use_sql_query_cache do
      create_subgroup_with_parent
      post_graphql(query, current_user: user) # warm-up

      control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
        post_graphql(query, current_user: user)
      end

      expect_graphql_errors_to_be_empty

      2.times { create_subgroup_with_parent }

      expect do
        post_graphql(query, current_user: user)
      end.not_to exceed_all_query_limit(control)

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:group, :descendant_groups, :nodes).size).to eq(group.descendants.count)
    end
  end
end
