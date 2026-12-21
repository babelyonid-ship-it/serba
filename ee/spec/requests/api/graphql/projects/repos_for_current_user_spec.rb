# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'getting the repositories of the current user', feature_category: :groups_and_projects do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }

  let(:query) do
    <<~GQL
      query {
        projects(membership: true) {
          pageInfo { endCursor hasNextPage }
          nodes {
            id
            fullPath
            webUrl
            httpUrlToRepo
            sshUrlToRepo
            repository { rootRef }
            userPermissions { adminOperations downloadCode pushCode }
          }
        }
      }
    GQL
  end

  def create_project
    create(:project, :small_repo, group: create(:group, parent: group), developers: user)
  end

  it 'does not execute N+1 queries', :use_sql_query_cache, :aggregate_failures do
    create_project
    post_graphql(query, current_user: user) # warm-up

    control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
      post_graphql(query, current_user: user)
    end

    expect_graphql_errors_to_be_empty

    2.times { create_project }

    expect { post_graphql(query, current_user: user) }.not_to exceed_all_query_limit(control)

    expect_graphql_errors_to_be_empty
    expect(graphql_data_at(:projects, :nodes).size).to eq(3)
  end
end
