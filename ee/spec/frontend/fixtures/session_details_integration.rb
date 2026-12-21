# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Session details (GraphQL fixtures)', type: :request, feature_category: :duo_agent_platform do
  include ApiHelpers
  include GraphqlHelpers
  include JavaScriptFixturesHelpers

  base_output_path = 'graphql/session_details/integration/'

  statuses = {
    running: 'get_agent_flow',
    failed: 'get_agent_flow_failed'
  }

  chat_log = [
    { 'message_type' => 'user', 'content' => 'Add a README to the project root', 'status' => 'success',
      'timestamp' => '2026-12-01T10:00:00Z', 'message_id' => 'user-1', 'tool_info' => nil },
    { 'message_type' => 'tool', 'content' => 'Made a plan', 'status' => 'success',
      'timestamp' => '2026-12-01T10:00:02Z', 'message_id' => 'tool-0',
      'tool_info' => { 'name' => 'todo_write', 'args' => { 'todos' => [
        { 'description' => 'Explore the project', 'status' => 'in_progress' }
      ] } } },
    { 'message_type' => 'tool', 'content' => 'Updated the plan', 'status' => 'success',
      'timestamp' => '2026-12-01T10:00:05Z', 'message_id' => 'tool-1',
      'tool_info' => { 'name' => 'todo_write', 'args' => { 'todos' => [
        { 'description' => 'Read the repository', 'status' => 'completed' },
        { 'description' => 'Write the README', 'status' => 'in_progress' },
        { 'description' => 'Open a merge request', 'status' => 'pending' }
      ] } } },
    { 'message_type' => 'agent', 'content' => 'I am writing the README now.', 'status' => 'success',
      'timestamp' => '2026-12-01T10:00:10Z', 'message_id' => 'agent-1', 'tool_info' => nil }
  ]

  let_it_be(:group, freeze: false) { create(:group) }
  let_it_be(:project, freeze: false) { create(:project, group: group, name: 'Handbook') }
  let_it_be(:user, freeze: false) { create(:user, developer_of: project) }

  let_it_be(:workflows, freeze: false) do
    statuses.keys.index_with do |status|
      create(:duo_workflows_workflow, status, project: project, user: user,
        goal: 'Add a README to the project root',
        title: "Add a README (#{status})").tap do |workflow|
        create(:duo_workflows_checkpoint, workflow: workflow, project: project,
          checkpoint: { 'channel_values' => { 'ui_chat_log' => chat_log } })
      end
    end
  end

  before do
    travel_to(workflows.values.flat_map(&:checkpoints).map(&:created_at).max + 1.second)

    stub_licensed_features(ai_workflows: true)
    allow_next_instance_of(::Ai::UserAuthorizer) do |authorizer|
      allow(authorizer).to receive_messages(allowed_to_use?: true)
    end
  end

  it 'session_details/integration/session_details.html' do
    allow_next_instance_of(::Gitlab::Llm::DuoChat) do |instance|
      allow(instance).to receive_messages(credits_available?: true, usage_billing_forbidden?: false)
    end
    sign_in(user)

    get project_automate_agent_session_path(project, workflows[:running])

    expect(response).to have_gitlab_http_status(:ok)
  end

  describe GraphQL::Query, 'get_agent_flow' do
    let(:query) do
      get_graphql_query_as_string('ai/duo_agents_platform/graphql/queries/get_agent_flow.query.graphql', ee: true)
    end

    statuses.each do |status, fixture_name|
      it "#{base_output_path}#{fixture_name}.query.graphql.json" do
        post_graphql(query, current_user: user,
          variables: { workflowId: workflows[status].to_global_id.to_s, messagesPageSize: 100 })

        expect_graphql_errors_to_be_empty

        node = graphql_data_at(:duo_workflow_workflows, :edges, 0, :node)
        expect(node['status']).to eq(status.to_s.upcase)
        expect(node.dig('latestCheckpoint', 'latestTodoDuoMessage')).to be_present
      end
    end
  end

  describe GraphQL::Query, 'get_agent_flow_linked_items' do
    it "#{base_output_path}get_agent_flow_linked_items.query.graphql.json" do
      query = get_graphql_query_as_string(
        'ai/duo_agents_platform/graphql/queries/get_agent_flow_linked_items.query.graphql', ee: true
      )

      post_graphql(query, current_user: user, variables: { workflowId: workflows[:running].to_global_id.to_s })

      expect_graphql_errors_to_be_empty
    end
  end

  describe GraphQL::Query, 'get_user_agent_flow_inbox' do
    it "#{base_output_path}get_user_agent_flow_inbox_with_session_details.query.graphql.json" do
      query = get_graphql_query_as_string(
        'ai/duo_agents_platform/graphql/queries/get_user_agent_flow_inbox.query.graphql', ee: true
      )

      post_graphql(query, current_user: user, variables: {
        type: 'non_foundational_chat_agents',
        sort: 'UPDATED_DESC',
        needsDecisionFirst: 20,
        allFirst: 20
      })

      expect_graphql_errors_to_be_empty
      expect(graphql_data.dig('all', 'edges').size).to eq(statuses.size)
    end
  end
end
