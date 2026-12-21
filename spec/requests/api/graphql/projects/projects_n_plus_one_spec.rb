# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'getting a collection of projects with their details', feature_category: :groups_and_projects do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:language) { create(:programming_language) }
  let_it_be(:upstream_root) { create(:group, :public) }

  let(:query) do
    <<~GQL
      query {
        projects(membership: true) {
          edges { node { id fullPath #{project_fields} } }
        }
      }
    GQL
  end

  # @note Every project is in its own subgroup and forks its own upstream in another subgroup, so a missing preload
  #   for the group, the upstream or the upstream's group shows up as one extra query per project.
  # @todo Give each upstream its own top-level group once granular token checks batch root namespaces:
  #   https://gitlab.com/gitlab-org/gitlab/-/work_items/648785
  def create_project
    upstream = create(:project, :public, group: create(:group, :public, parent: upstream_root))
    fork_network = create(:fork_network, root_project: upstream)

    create(:project, :small_repo, group: create(:group, parent: group), detected_repository_languages: true,
      developers: user).tap do |project|
      create(:repository_language, project: project, programming_language: language)
      create(:fork_network_member, project: project, fork_network: fork_network, forked_from_project: upstream)
    end
  end

  where(:project_fields) do
    [
      'openIssuesCount',
      'repository { rootRef }',
      'statistics { repositorySize commitCount }',
      'namespace { id fullName path }',
      'group { id fullPath description }',
      'languages { name share }',
      'forkedFrom { id fullPath }',
      'userPermissions { adminOperations downloadCode pushCode }'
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
