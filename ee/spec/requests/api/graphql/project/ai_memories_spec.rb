# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Query.project.aiMemories', feature_category: :duo_agent_platform do
  include GraphqlHelpers
  include_context 'with project memory access'

  let_it_be(:older) { create(:ai_project_memory, project: project, user: user, summary: 'Start GDK first') }
  let_it_be(:newer) { create(:ai_project_memory, project: project, user: user, summary: 'Use --fail-fast') }
  let_it_be(:foreign) { create(:ai_project_memory, project: project, user: create(:user, developer_of: project)) }

  let(:args) { {} }
  let(:query) do
    graphql_query_for(:project, { full_path: project.full_path },
      query_graphql_field(:ai_memories, args, 'nodes { id summary content createdAt }'))
  end

  let(:memories) { graphql_data_at(:project, :ai_memories, :nodes) }

  it 'returns the entries of the current user, newest first' do
    post_graphql(query, current_user: user)

    expect(memories.pluck('id')).to eq([newer.opaque_id, older.opaque_id])
    expect(memories.first).to include('summary' => newer.summary, 'content' => newer.content)
  end

  it 'does not run more queries as entries grow' do
    post_graphql(query, current_user: user)

    control = ActiveRecord::QueryRecorder.new(skip_cached: false) { post_graphql(query, current_user: user) }

    create_list(:ai_project_memory, 2, project: project, user: user)

    expect { post_graphql(query, current_user: user) }.not_to exceed_all_query_limit(control)
  end

  context 'with ids' do
    let(:args) { { ids: [older.opaque_id] } }

    it 'returns only the entries with those IDs' do
      post_graphql(query, current_user: user)

      expect(memories.pluck('id')).to eq([older.opaque_id])
    end
  end

  context 'with the ID of another user' do
    let(:args) { { ids: [foreign.opaque_id] } }

    it 'returns a not found error' do
      post_graphql(query, current_user: user)

      expect_graphql_errors_to_include('Memory not found.')
    end
  end

  context 'with a null ID list' do
    let(:args) { { ids: nil } }

    it 'returns every entry of the current user' do
      post_graphql(query, current_user: user)

      expect(memories.pluck('id')).to eq([newer.opaque_id, older.opaque_id])
    end
  end

  context 'with an empty ID list' do
    let(:args) { { ids: [] } }

    it 'returns an argument error' do
      post_graphql(query, current_user: user)

      expect_graphql_errors_to_include('ids is too short (minimum is 1)')
    end
  end

  context 'with more IDs than the field accepts' do
    let(:max) { ::Ai::ProjectMemories::BaseService::MAX_IDS }
    let(:args) { { ids: Array.new(max + 1) { |index| "#{index + 1}-#{older.created_at.to_i}" } } }

    it 'returns an argument error' do
      post_graphql(query, current_user: user)

      expect_graphql_errors_to_include("ids is too long (maximum is #{max})")
    end
  end

  context 'when the project memory feature flag is off' do
    before do
      stub_feature_flags(project_memory: false)
    end

    it 'returns no entries and the access error' do
      post_graphql(query, current_user: user)

      expect(graphql_data_at(:project, :ai_memories)).to be_nil
      expect_graphql_errors_to_include(no_access_message)
    end
  end

  context 'with a session token' do
    it 'returns the entries of the session owner' do
      post_graphql(query, current_user: nil, token: { oauth_access_token: session_oauth_token(interactive_workflow) })

      expect(graphql_errors).to be_nil
      expect(memories.pluck('id')).to eq([newer.opaque_id, older.opaque_id])
    end

    it 'refuses a token bound to a session in another project' do
      token = session_oauth_token(interactive_workflow(project: other_project))

      post_graphql(query, current_user: nil, token: { oauth_access_token: token })

      expect(graphql_data_at(:project, :ai_memories)).to be_nil
      expect_graphql_errors_to_include(session_refused_message)
    end
  end

  it 'can be resolved for only one project per request' do
    post_graphql(
      graphql_query_for(:projects, { ids: [project.to_global_id.to_s, other_project.to_global_id.to_s] },
        query_graphql_field(:nodes, {}, query_graphql_field(:ai_memories, {}, 'nodes { id }'))),
      current_user: user
    )

    expect_graphql_errors_to_include(/can be requested only for 1 Project/)
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL',
    [:read_project, :read_ai_project_memory] do
    let(:boundary_object) { project }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }
  end

  it_behaves_like 'denying a granular token that only authorizes the parent of a field', :read_project do
    let(:boundary_object) { project }
    let(:request) { post_graphql(query, token: { personal_access_token: pat }) }
    let(:parent_data_path) { %i[project] }
    let(:field_data_path) { %i[project ai_memories] }
  end
end
