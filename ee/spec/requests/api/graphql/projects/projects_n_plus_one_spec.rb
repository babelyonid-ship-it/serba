# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'getting a collection of projects with their EE details', feature_category: :groups_and_projects do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }

  let(:query) do
    <<~GQL
      query {
        projects(membership: true) {
          edges { node { id fullPath #{project_fields} } }
        }
      }
    GQL
  end

  before do
    stub_licensed_features(security_dashboard: true, security_inventory: true)
  end

  # @note Every project is in its own subgroup, so a missing preload for the project or its group shows up as one
  #   extra query per project.
  def create_project
    create(:project, group: create(:group, parent: group), developers: user).tap do |project|
      create(:vulnerability_statistic, project: project, critical: 1)
    end
  end

  where(:project_fields) do
    [
      'vulnerabilityStatistic { critical high total }',
      'mergeRequestsDisableCommittersApproval'
    ]
  end

  with_them do
    it 'does not execute N+1 queries', :request_store, :use_sql_query_cache, :aggregate_failures do
      create_project
      post_graphql(query, current_user: user)

      control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
        post_graphql(query, current_user: user)
      end

      expect_graphql_errors_to_be_empty

      2.times { create_project }

      expect { post_graphql(query, current_user: user) }.to issue_same_number_of_queries_as(control)

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:projects, :edges).size).to eq(3)
    end
  end
end
