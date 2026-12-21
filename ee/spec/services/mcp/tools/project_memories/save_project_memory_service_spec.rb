# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::ProjectMemories::SaveProjectMemoryService, feature_category: :mcp_server do
  include_context 'with project memory access'

  let(:service) { described_class.new(name: 'save_project_memory') }
  let(:arguments) { { project_id: project.full_path, summary: 'Start GDK first', content: 'Run gdk start.' } }

  subject(:result) { service.execute(params: { arguments: arguments }) }

  before do
    service.set_cred(current_user: current_user, access_token: access_token)
  end

  def session_token(workflow)
    create(:oauth_access_token, user: user, scopes: [:ai_workflows, :mcp, "duo_workflow:#{workflow.id}"])
  end

  describe 'class configuration' do
    it 'is registered as an EE GraphQL tool' do
      expect(::EE::Mcp::Tools::Manager::EE_GRAPHQL_TOOLS).to include('save_project_memory' => described_class)
    end

    it 'locks the input schema' do
      expect(described_class.version_metadata('0.1.0')[:input_schema]).to eq({
        type: 'object',
        required: %w[project_id summary content],
        properties: {
          project_id: {
            type: 'string',
            description: 'ID or full path of the project, for example gitlab-org/gitlab.'
          },
          summary: {
            type: 'string',
            minLength: 1,
            maxLength: 200,
            description: 'One-line summary, shown when entries are listed.'
          },
          content: {
            type: 'string',
            minLength: 1,
            maxLength: 2048,
            description: 'Full text of the entry, in Markdown.'
          },
          replaces: {
            type: 'array',
            description: 'Opaque IDs of the entries this entry replaces, as returned by list_project_memories.',
            items: { type: 'string' },
            maxItems: 50
          }
        }
      })
    end
  end

  describe '#execute' do
    it 'saves the entry and returns it', :aggregate_failures do
      expect { result }.to change { Ai::ProjectMemory.for_user_and_project(user, project).count }.by(1)

      memory = Ai::ProjectMemory.for_user_and_project(user, project).last
      expect(result[:isError]).to be(false)
      expect(result[:structuredContent]['memory']).to eq(
        'id' => memory.opaque_id,
        'summary' => 'Start GDK first',
        'content' => 'Run gdk start.',
        'createdAt' => memory.created_at.iso8601
      )
    end

    context 'with replaces' do
      let_it_be(:replaced) { create(:ai_project_memory, project: project, user: user) }

      let(:arguments) { super().merge(replaces: [replaced.opaque_id]) }

      it 'deletes the replaced entry', :aggregate_failures do
        expect(result[:isError]).to be(false)
        expect(Ai::ProjectMemory.with_opaque_ids(replaced.opaque_id)).to be_empty
      end

      context 'when the token is bound to an autonomous session' do
        let(:access_token) { session_token(autonomous_workflow) }

        it 'returns the error and keeps the entry', :aggregate_failures do
          expect(result[:isError]).to be(true)
          expect(result[:content].first[:text]).to include('Only interactive sessions can replace project memory.')
          expect(Ai::ProjectMemory.with_opaque_ids(replaced.opaque_id)).to be_present
        end
      end
    end

    context 'when the token is bound to an interactive session in the project' do
      let(:access_token) { session_token(interactive_workflow) }

      it 'records the session on the entry' do
        result

        expect(Ai::ProjectMemory.for_user_and_project(user, project).last.source_workflow).to be_present
      end
    end

    context 'when project memory is not available for the project' do
      before do
        stub_feature_flags(project_memory: false)
      end

      it 'returns the access error', :aggregate_failures do
        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include(no_access_message)
      end
    end

    context 'when the user is rate limited' do
      before do
        allow(::Gitlab::ApplicationRateLimiter).to receive(:throttled?).and_call_original
        allow(::Gitlab::ApplicationRateLimiter).to receive(:throttled?)
          .with(:ai_project_memory_write, anything).and_return(true)
      end

      it 'returns a rate-limited error with a retry hint', :aggregate_failures do
        expect(result[:isError]).to be(true)
        expect(result[:structuredContent][:error]).to include(
          type: ::Mcp::Tools::Base::Response::RATE_LIMITED_ERROR_TYPE,
          limit: 'ai_project_memory_write',
          retry_after_seconds: be_positive
        )
      end
    end

    context 'when the summary is too long' do
      let(:arguments) { super().merge(summary: 'a' * 201) }

      it 'rejects the call', :aggregate_failures do
        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('summary')
      end
    end
  end
end
