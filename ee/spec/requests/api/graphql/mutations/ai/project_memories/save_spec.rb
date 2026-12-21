# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Mutation.aiProjectMemorySave', :clean_gitlab_redis_rate_limiting,
  feature_category: :duo_agent_platform do
  include GraphqlHelpers
  include_context 'with project memory access'

  let(:params) { { project_path: project.full_path, summary: 'Start GDK first', content: 'Services must be up.' } }
  let(:mutation) { graphql_mutation(:ai_project_memory_save, params) }
  let(:saved) { graphql_mutation_response(:ai_project_memory_save) }

  it 'saves an entry for the current user' do
    expect { post_graphql_mutation(mutation, current_user: user) }
      .to change { Ai::ProjectMemory.for_user_and_project(user, project).count }.by(1)

    expect(saved['errors']).to be_empty
    expect(saved['memory']).to include('summary' => 'Start GDK first', 'content' => 'Services must be up.')
  end

  %i[interactive autonomous].each do |kind|
    context "with a token bound to an #{kind} session" do
      let(:token) { session_oauth_token(send(:"#{kind}_workflow")) }

      it 'saves the entry and returns it with the opaque ID a later replace or delete needs' do
        expect { post_graphql_mutation(mutation, current_user: nil, token: { oauth_access_token: token }) }
          .to change { Ai::ProjectMemory.for_user_and_project(user, project).count }.by(1)

        saved_entry = Ai::ProjectMemory.for_user_and_project(user, project).order_by_created_at_desc.first

        expect(saved['errors']).to be_empty
        expect(saved['memory']).to include('summary' => 'Start GDK first', 'id' => saved_entry.opaque_id)
      end
    end
  end

  context 'with replaces' do
    let_it_be(:replaced) { create(:ai_project_memory, project: project, user: user) }

    let(:params) { super().merge(replaces: [replaced.opaque_id]) }

    it 'deletes the replaced entry' do
      post_graphql_mutation(mutation, current_user: user)

      expect(saved['errors']).to be_empty
      expect(Ai::ProjectMemory.find_by(id: replaced.id)).to be_nil
    end

    context 'with a token bound to an autonomous session' do
      let(:token) { session_oauth_token(autonomous_workflow) }

      it 'returns the refusal of the service' do
        post_graphql_mutation(mutation, current_user: nil, token: { oauth_access_token: token })

        expect(saved['memory']).to be_nil
        expect(saved['errors']).to contain_exactly(
          s_('AiProjectMemory|Only interactive sessions can replace project memory.')
        )
      end
    end
  end

  context 'when the summary is longer than the entries allow' do
    let(:params) { super().merge(summary: 'x' * (Ai::ProjectMemory::SUMMARY_MAX_LENGTH + 1)) }

    it 'returns the validation error' do
      post_graphql_mutation(mutation, current_user: user)

      expect(saved['memory']).to be_nil
      expect(saved['errors'].first).to include('Summary is too long')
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

      expect(saved).to be_nil
      expect_graphql_errors_to_include(::Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
    end
  end

  it_behaves_like 'authorizing granular token permissions for GraphQL', :create_ai_project_memory do
    # Only `errors` is selected: reading the saved entry back needs `read_ai_project_memory` as well.
    let(:authz_mutation) { graphql_mutation(:ai_project_memory_save, params, 'errors') }
    let(:boundary_object) { project }
    let(:request) { post_graphql_mutation(authz_mutation, token: { personal_access_token: pat }) }
  end
end
