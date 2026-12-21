# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'getting branch rules for a collection of projects', feature_category: :source_code_management do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }

  let(:query) do
    <<~GQL
      query {
        projects(membership: true) {
          nodes {
            id
            branchRules {
              nodes {
                name
                isDefault
                branchProtection {
                  mergeAccessLevels { nodes { accessLevel accessLevelDescription } }
                }
              }
            }
          }
        }
      }
    GQL
  end

  def create_project_with_protected_branches
    create(:project, :small_repo, group: create(:group, parent: group)).tap do |project|
      project.add_maintainer(user)
      create(:protected_branch, project: project, name: 'main')
      create(:protected_branch, project: project, name: 'release')
    end
  end

  # @note Protected branches, approval rules and access levels are still queried per project, so only the
  #   project record lookups are compared.
  def shared_record_queries(recorder)
    recorder.log.grep(/FROM "project_features"|FROM "routes"|FROM find_projects_by_id|"namespaces"."type" = 'Project'/)
  end

  it 'does not load project records once per project', :request_store, :use_sql_query_cache,
    :aggregate_failures do
    create_project_with_protected_branches
    post_graphql(query, current_user: user)

    control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
      post_graphql(query, current_user: user)
    end

    expect_graphql_errors_to_be_empty

    2.times { create_project_with_protected_branches }

    recorder = ActiveRecord::QueryRecorder.new(skip_cached: false) do
      post_graphql(query, current_user: user)
    end

    expect_graphql_errors_to_be_empty
    expect(graphql_data_at(:projects, :nodes).size).to eq(3)
    expect(shared_record_queries(recorder).size).to eq(shared_record_queries(control).size)
  end
end
