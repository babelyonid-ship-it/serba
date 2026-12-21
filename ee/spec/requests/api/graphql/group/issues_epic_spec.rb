# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'getting group issues with their epic', feature_category: :team_planning do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:epic_group) { create(:group, parent: group) }
  let_it_be(:project) { create(:project, group: group) }

  let(:query) do
    graphql_query_for('group', { 'fullPath' => group.full_path }, <<~QUERY)
      issues {
        nodes {
          id
          title
          epic { id iid title group { id fullPath } }
        }
      }
    QUERY
  end

  before_all do
    group.add_owner(user)
  end

  before do
    stub_licensed_features(epics: true)
  end

  def create_issue_in_epic
    create(:issue, project: project).tap do |issue|
      create(:epic_issue, epic: create(:epic, group: epic_group), issue: issue)
    end
  end

  def shared_record_queries(recorder)
    recorder.log.grep(/FROM "routes"|FROM find_namespaces_by_id|FROM "namespaces"/)
  end

  it 'does not load the epic group, namespace or routes once per issue', :aggregate_failures, :request_store,
    :use_sql_query_cache do
    create_issue_in_epic
    post_graphql(query, current_user: user) # warm-up

    control = ActiveRecord::QueryRecorder.new(skip_cached: false) do
      post_graphql(query, current_user: user)
    end

    expect_graphql_errors_to_be_empty

    2.times { create_issue_in_epic }

    recorder = ActiveRecord::QueryRecorder.new(skip_cached: false) do
      post_graphql(query, current_user: user)
    end

    expect_graphql_errors_to_be_empty
    expect(graphql_data_at(:group, :issues, :nodes).size).to eq(3)
    expect(shared_record_queries(recorder).size).to eq(shared_record_queries(control).size)
  end
end
