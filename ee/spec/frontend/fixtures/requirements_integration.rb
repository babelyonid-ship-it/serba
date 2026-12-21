# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Requirements Integration (GraphQL fixtures)', type: :request, feature_category: :requirements_management do
  include ApiHelpers
  include GraphqlHelpers
  include JavaScriptFixturesHelpers

  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user, maintainer_of: project) }

  # created_at keeps requirement_1 first in the default newest-first list.
  let_it_be(:requirement_1) do
    create(:work_item, :requirement, project: project, title: 'Some requirement-1',
      description: 'Sample description', author: user, created_at: 5.days.ago, updated_at: 2.days.ago).requirement
  end

  let_it_be(:requirement_2) do
    create(:work_item, :requirement, project: project, title: 'Some requirement-2',
      description: 'Sample description', author: user, created_at: 6.days.ago, updated_at: 2.days.ago).requirement
  end

  let_it_be(:requirement_3) do
    create(:work_item, :requirement, project: project, title: 'Some requirement-3',
      description: 'Sample description', author: user, created_at: 7.days.ago, updated_at: 2.days.ago).requirement
  end

  base_output_path = 'graphql/requirements/integration/'
  queries_path = 'requirements/queries/'

  before do
    stub_licensed_features(requirements: true)
    sign_in(user)
  end

  describe GraphQL::Query do
    it "#{base_output_path}project_requirements_ee.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}project_requirements.query.graphql", ee: true)

      post_graphql(query, current_user: user, variables: {
        projectPath: project.full_path, state: 'OPENED', firstPageSize: 20, sortBy: 'CREATED_DESC'
      })

      expect_graphql_errors_to_be_empty
      expect(graphql_data.dig('project', 'requirements', 'nodes').size).to eq(3)
    end

    it "#{base_output_path}project_requirements.query.graphql.json" do
      query = get_graphql_query_as_string("#{queries_path}project_requirements_count.query.graphql", ee: true)

      post_graphql(query, current_user: user, variables: { projectPath: project.full_path })

      expect_graphql_errors_to_be_empty
    end

    # The title and description are what the Jest spec types onto the first requirement's.
    it "#{base_output_path}update_requirement.mutation.graphql.json" do
      mutation = get_graphql_query_as_string("#{queries_path}update_requirement.mutation.graphql", ee: true)

      post_graphql(mutation, current_user: user, variables: {
        updateRequirementInput: {
          projectPath: project.full_path,
          iid: requirement_1.iid.to_s,
          title: 'Some requirement-1Foobar',
          description: 'Sample descriptionBaz',
          lastTestReportState: 'PASSED'
        }
      })

      expect_graphql_errors_to_be_empty
      expect(graphql_data.dig('updateRequirement', 'errors')).to be_empty
    end
  end
end
