# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'GitLab Intelligence Integration (GraphQL fixtures)', type: :request,
  feature_category: :custom_dashboards_foundation do
  include ApiHelpers
  include GraphqlHelpers
  include JavaScriptFixturesHelpers

  let_it_be(:user) { create(:user) }

  base_output_path = 'graphql/explore/gitlab_intelligence/integration/'

  it "#{base_output_path}get_gitlab_intelligence_config.query.graphql.json" do
    query = get_graphql_query_as_string(
      'explore/gitlab_intelligence/graphql/get_gitlab_intelligence_config.query.graphql', ee: true)

    post_graphql(query, current_user: user)

    expect_graphql_errors_to_be_empty
    expect(graphql_data_at(:gitlab_intelligence_config)).to include('dataSourceClickhouse' => false)
  end
end
