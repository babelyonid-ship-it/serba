# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'getting the projects of an organization', feature_category: :organization do
  include GraphqlHelpers

  let_it_be(:organization) { create(:organization) }
  let_it_be(:user) { create(:user, organization: organization) }
  let_it_be(:group) { create(:group, organization: organization) }

  let(:query) do
    <<~GQL
      query {
        organization(id: "#{organization.to_global_id}") {
          projects { nodes { id group { id fullPath description } } }
        }
      }
    GQL
  end

  before_all do
    group.add_owner(user)
  end

  # @note Each project is in its own subgroup, so a missing group preload shows up as one extra query per project.
  def add_project
    create(:project, organization: organization, group: create(:group, parent: group, organization: organization))
  end

  it 'does not execute N+1 queries', :request_store, :use_sql_query_cache, :aggregate_failures do
    add_project
    post_graphql(query, current_user: user)

    control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
      post_graphql(query, current_user: user)
    end

    expect_graphql_errors_to_be_empty

    2.times { add_project }

    expect { post_graphql(query, current_user: user) }.to issue_same_number_of_queries_as(control)

    expect_graphql_errors_to_be_empty
    expect(graphql_data_at(:organization, :projects, :nodes).size).to eq(3)
  end
end
