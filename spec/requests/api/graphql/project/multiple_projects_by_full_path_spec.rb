# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'getting several projects by full path in one query', feature_category: :groups_and_projects do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }

  let(:projects) { [] }

  # @note Not a `let`: it has to be rebuilt after projects are added.
  def query(full_paths = projects.map(&:full_path))
    fields = <<~FIELDS
      id
      fullPath
      webUrl
      httpUrlToRepo
      sshUrlToRepo
      repository { rootRef }
      userPermissions { adminOperations downloadCode pushCode }
    FIELDS

    selections = full_paths.each_with_index.map do |full_path, index|
      %(project#{index}: project(fullPath: "#{full_path}") { #{fields} })
    end

    "{ #{selections.join("\n")} }"
  end

  def add_project
    projects << create(:project, :small_repo, group: create(:group, parent: group), developers: user)
  end

  def resolved_full_paths
    graphql_data.values.map { |project| project&.dig('fullPath') }
  end

  it 'does not execute N+1 queries for a batch of two or more projects', :request_store, :use_sql_query_cache,
    :aggregate_failures do
    2.times { add_project }
    post_graphql(query, current_user: user)

    control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
      post_graphql(query, current_user: user)
    end

    expect_graphql_errors_to_be_empty

    2.times { add_project }

    expect { post_graphql(query, current_user: user) }.to issue_same_number_of_queries_as(control)

    expect_graphql_errors_to_be_empty
    expect(resolved_full_paths).to match_array(projects.map(&:full_path))
  end

  it 'returns null for a project the user cannot read in the same batch', :aggregate_failures do
    2.times { add_project }
    private_project = create(:project, :private, group: create(:group, :private))

    post_graphql(query(projects.map(&:full_path) + [private_project.full_path]), current_user: user)

    expect_graphql_errors_to_be_empty
    expect(resolved_full_paths).to contain_exactly(*projects.map(&:full_path), nil)
  end
end
