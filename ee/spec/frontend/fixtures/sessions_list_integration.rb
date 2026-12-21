# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Sessions list (GraphQL fixtures)', type: :request, feature_category: :duo_agent_platform do
  include ApiHelpers
  include GraphqlHelpers
  include JavaScriptFixturesHelpers

  base_output_path = 'graphql/sessions_list/integration/'

  let_it_be(:group, freeze: false) { create(:group) }
  let_it_be(:project, freeze: false) { create(:project, :repository, group: group, name: 'Handbook') }
  let_it_be(:user, freeze: false) { create(:user, developer_of: project) }
  let_it_be(:merge_request, freeze: false) do
    create(:merge_request, source_project: project, title: 'Add a README', iid: 7)
  end

  let_it_be(:linked_workflow, freeze: false) do
    create(:duo_workflows_workflow, project: project, user: user, environment: :web,
      merge_request: merge_request, title: 'Review the README merge request').tap do |w|
      create(:duo_workflows_workflow_merge_request, workflow: w, merge_request: merge_request)
    end
  end

  let_it_be(:other_workflow, freeze: false) do
    create(:duo_workflows_workflow, project: project, user: user, environment: :web,
      title: 'Fix the failing pipeline')
  end

  let(:missing_merge_request_iid) { '8' }

  let(:list_variables) do
    { projectPath: project.full_path, first: 20, type: 'non_foundational_chat_agents', sort: 'UPDATED_DESC' }
  end

  before do
    stub_licensed_features(ai_workflows: true)
    allow(::Gitlab::Llm::StageCheck).to receive(:available?).and_return(true)
    allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
      allow(authorizer).to receive_messages(allowed_to_use?: true)
    end
  end

  it 'sessions_list/integration/sessions_list.html' do
    allow_next_instance_of(::Gitlab::Llm::DuoChat) do |instance|
      allow(instance).to receive_messages(credits_available?: true, usage_billing_forbidden?: false)
    end
    sign_in(user)

    get project_automate_agent_sessions_path(project)

    expect(response).to have_gitlab_http_status(:ok)
  end

  describe GraphQL::Query, 'get_agent_flows' do
    let(:query) do
      get_graphql_query_as_string('ai/duo_agents_platform/graphql/queries/get_agent_flows.query.graphql', ee: true)
    end

    it "#{base_output_path}get_agent_flows.query.graphql.json" do
      post_graphql(query, current_user: user, variables: list_variables)

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :duo_workflow_workflows, :edges).size).to eq(2)
    end

    it "#{base_output_path}get_agent_flows_missing_merge_request.query.graphql.json" do
      post_graphql(query, current_user: user,
        variables: list_variables.merge(mergeRequestIid: missing_merge_request_iid))

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :duo_workflow_workflows, :edges)).to be_empty
    end

    it "#{base_output_path}get_agent_flows_merge_request.query.graphql.json" do
      post_graphql(query, current_user: user,
        variables: list_variables.merge(mergeRequestIid: merge_request.iid.to_s))

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :duo_workflow_workflows, :edges, :node, :title))
        .to eq(['Review the README merge request'])
    end
  end

  describe GraphQL::Query, 'get_sessions_merge_request' do
    let(:query) do
      get_graphql_query_as_string(
        'ai/duo_agents_platform/graphql/queries/get_sessions_merge_request.query.graphql', ee: true
      )
    end

    it "#{base_output_path}get_sessions_merge_request.query.graphql.json" do
      post_graphql(query, current_user: user,
        variables: { projectPath: project.full_path, iid: merge_request.iid.to_s })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :merge_request, :id)).to eq(merge_request.to_global_id.to_s)
    end

    it "#{base_output_path}get_sessions_merge_request_missing.query.graphql.json" do
      post_graphql(query, current_user: user,
        variables: { projectPath: project.full_path, iid: missing_merge_request_iid })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :merge_request)).to be_nil
    end
  end

  describe GraphQL::Query, 'search_sessions_merge_requests' do
    let(:query) do
      get_graphql_query_as_string(
        'ai/duo_agents_platform/graphql/queries/search_sessions_merge_requests.query.graphql', ee: true
      )
    end

    it "#{base_output_path}search_sessions_merge_requests.query.graphql.json" do
      post_graphql(query, current_user: user, variables: { projectPath: project.full_path })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :merge_requests, :nodes, :title)).to eq(['Add a README'])
    end

    it "#{base_output_path}search_sessions_merge_requests_iid.query.graphql.json" do
      post_graphql(query, current_user: user,
        variables: { projectPath: project.full_path, iids: [merge_request.iid.to_s] })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :merge_requests, :nodes, :title)).to eq(['Add a README'])
    end

    it "#{base_output_path}search_sessions_merge_requests_missing_iid.query.graphql.json" do
      post_graphql(query, current_user: user,
        variables: { projectPath: project.full_path, iids: [missing_merge_request_iid] })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :merge_requests, :nodes)).to be_empty
    end

    it "#{base_output_path}search_sessions_merge_requests_no_match.query.graphql.json" do
      post_graphql(query, current_user: user,
        variables: { projectPath: project.full_path, search: 'abc', in: ['TITLE'] })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :merge_requests, :nodes)).to be_empty
    end
  end

  describe GraphQL::Query, 'get_flow_types' do
    it "#{base_output_path}get_flow_types.query.graphql.json" do
      query = get_graphql_query_as_string(
        'ai/duo_agents_platform/graphql/queries/get_flow_types.query.graphql', ee: true
      )

      post_graphql(query, current_user: user)

      expect_graphql_errors_to_be_empty
    end
  end
end
