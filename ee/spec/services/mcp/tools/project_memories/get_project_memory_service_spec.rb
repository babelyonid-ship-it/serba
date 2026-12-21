# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::ProjectMemories::GetProjectMemoryService, feature_category: :mcp_server do
  include_context 'with project memory access'

  let_it_be(:older) { create(:ai_project_memory, project: project, user: user, created_at: 2.days.ago) }
  let_it_be(:newer) { create(:ai_project_memory, project: project, user: user, created_at: 1.day.ago) }
  let_it_be(:foreign) { create(:ai_project_memory, project: project, user: create(:user, developer_of: project)) }

  let(:service) { described_class.new(name: 'get_project_memory') }
  let(:arguments) { { project_id: project.full_path, memory_ids: [older.opaque_id, newer.opaque_id] } }

  subject(:result) { service.execute(params: { arguments: arguments }) }

  before do
    service.set_cred(current_user: current_user, access_token: access_token)
  end

  describe 'class configuration' do
    it 'is registered as an EE GraphQL tool' do
      expect(::EE::Mcp::Tools::Manager::EE_GRAPHQL_TOOLS).to include('get_project_memory' => described_class)
    end

    it 'locks the input schema' do
      expect(described_class.version_metadata('0.1.0')[:input_schema]).to eq({
        type: 'object',
        required: %w[project_id memory_ids],
        properties: {
          project_id: {
            type: 'string',
            description: 'ID or full path of the project, for example gitlab-org/gitlab.'
          },
          memory_ids: {
            type: 'array',
            description: 'Opaque IDs of the entries, as returned by list_project_memories.',
            items: { type: 'string' },
            minItems: 1,
            maxItems: 50
          }
        }
      })
    end
  end

  describe '#execute' do
    it 'returns the full content of the entries, newest first', :aggregate_failures do
      expect(result[:isError]).to be(false)
      expect(result[:structuredContent]).to eq({
        'memories' => [newer, older].map do |memory|
          {
            'id' => memory.opaque_id,
            'summary' => memory.summary,
            'content' => memory.content,
            'createdAt' => memory.created_at.iso8601
          }
        end
      })
    end

    context 'with the ID of an entry of another user' do
      let(:arguments) { { project_id: project.full_path, memory_ids: [foreign.opaque_id] } }

      it 'returns a not found error', :aggregate_failures do
        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('Memory not found.')
      end
    end

    context 'without memory IDs' do
      let(:arguments) { { project_id: project.full_path, memory_ids: [] } }

      it 'rejects the call', :aggregate_failures do
        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('memory_ids is invalid')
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

    it_behaves_like 'an MCP tool that avoids N+1 queries' do
      def create_additional_records
        arguments[:memory_ids] << create(:ai_project_memory, project: project, user: user).opaque_id
      end
    end
  end
end
