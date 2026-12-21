# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Mutation.aiProjectMemoryDelete', :clean_gitlab_redis_rate_limiting,
  feature_category: :duo_agent_platform do
  include GraphqlHelpers
  include_context 'with project memory access'

  let_it_be(:memory) { create(:ai_project_memory, project: project, user: user) }

  let(:params) { { project_path: project.full_path, id: memory.opaque_id } }
  let(:mutation) { graphql_mutation(:ai_project_memory_delete, params) }
  let(:deleted) { graphql_mutation_response(:ai_project_memory_delete) }

  it 'deletes the entry of the current user' do
    expect { post_graphql_mutation(mutation, current_user: user) }
      .to change { Ai::ProjectMemory.for_user_and_project(user, project).count }.by(-1)

    expect(deleted['errors']).to be_empty
  end

  context 'with an ID that no entry has' do
    let(:params) { super().merge(id: "#{non_existing_record_id}-#{Time.current.to_i}") }

    it 'returns the not found error of the service' do
      post_graphql_mutation(mutation, current_user: user)

      expect(deleted['errors']).to contain_exactly(s_('AiProjectMemory|Memory not found.'))
    end
  end

  context 'with a token bound to an autonomous session' do
    let(:token) { session_oauth_token(autonomous_workflow) }

    it 'returns the refusal of the service' do
      post_graphql_mutation(mutation, current_user: nil, token: { oauth_access_token: token })

      expect(deleted['errors']).to contain_exactly(
        s_('AiProjectMemory|Only interactive sessions can delete project memory.')
      )
    end
  end

  context 'when the caller is rate limited' do
    before do
      allow(::Gitlab::ApplicationRateLimiter).to receive(:throttled?)
        .with(::Ai::ProjectMemories::BaseService::WRITE_RATE_LIMIT, scope: { user: user, project: project })
        .and_return(true)
    end

    it 'returns a rate limited error with a retry hint', :aggregate_failures do
      post_graphql_mutation(mutation, current_user: user)

      expect(graphql_errors.first['extensions'])
        .to include('error_type' => 'rate_limited', 'limit' => 'ai_project_memory_write')
      expect(graphql_errors.first['extensions']['retry_after_seconds']).to be_positive
    end
  end

  context 'when the project memory feature flag is off' do
    before do
      stub_feature_flags(project_memory: false)
    end

    it 'refuses the mutation', :aggregate_failures do
      post_graphql_mutation(mutation, current_user: user)

      expect(deleted).to be_nil
      expect_graphql_errors_to_include(::Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
    end
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', :delete_ai_project_memory do
    let(:boundary_object) { project }
    let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }
  end
end
