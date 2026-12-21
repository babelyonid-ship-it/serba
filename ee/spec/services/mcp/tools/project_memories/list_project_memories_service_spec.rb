# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::ProjectMemories::ListProjectMemoriesService, feature_category: :mcp_server do
  include_context 'with project memory access'

  let_it_be(:older) { create(:ai_project_memory, project: project, user: user, created_at: 2.days.ago) }
  let_it_be(:newer) { create(:ai_project_memory, project: project, user: user, created_at: 1.day.ago) }
  let_it_be(:foreign) { create(:ai_project_memory, project: project, user: create(:user, developer_of: project)) }

  let(:service) { described_class.new(name: 'list_project_memories') }
  let(:arguments) { { project_id: project.full_path } }

  subject(:result) { service.execute(params: { arguments: arguments }) }

  before do
    service.set_cred(current_user: current_user, access_token: access_token)
  end

  describe 'class configuration' do
    it 'is registered as an EE GraphQL tool' do
      expect(::EE::Mcp::Tools::Manager::EE_GRAPHQL_TOOLS).to include('list_project_memories' => described_class)
    end

    it 'locks the input schema' do
      expect(described_class.version_metadata('0.1.0')[:input_schema]).to eq({
        type: 'object',
        required: %w[project_id],
        properties: {
          project_id: {
            type: 'string',
            description: 'ID or full path of the project, for example gitlab-org/gitlab.'
          },
          after: {
            type: 'string',
            description: 'Cursor for forward pagination of entries. Use pageInfo.endCursor from a previous response.'
          },
          first: {
            type: 'integer',
            description: 'Number of entries to return after the cursor (forward pagination). Max 100.',
            minimum: 1,
            maximum: 100
          }
        }
      })
    end
  end

  describe '#execute' do
    it "returns the summaries of the user's entries, newest first", :aggregate_failures do
      expect(result[:isError]).to be(false)
      expect(result[:structuredContent]['memories']).to eq([
        { 'id' => newer.opaque_id, 'summary' => newer.summary, 'createdAt' => newer.created_at.iso8601 },
        { 'id' => older.opaque_id, 'summary' => older.summary, 'createdAt' => older.created_at.iso8601 }
      ])
      expect(result[:structuredContent]['pageInfo']).to include('hasNextPage' => false)
    end

    it 'accepts the numeric project ID' do
      arguments[:project_id] = project.id.to_s

      expect(result[:structuredContent]['memories'].pluck('id')).to eq([newer.opaque_id, older.opaque_id])
    end

    context 'with cursor pagination' do
      let(:arguments) { { project_id: project.full_path, first: 1 } }

      it 'returns the next page from the cursor' do
        cursor = result[:structuredContent].dig('pageInfo', 'endCursor')

        next_page = service.execute(params: { arguments: arguments.merge(after: cursor) })

        expect(next_page[:structuredContent]['memories'].pluck('id')).to eq([older.opaque_id])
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

    context 'when the token is bound to a session in another project' do
      let(:access_token) do
        create(:oauth_access_token, user: user,
          scopes: [:ai_workflows, :mcp, "duo_workflow:#{interactive_workflow(project: other_project).id}"])
      end

      it 'returns the session error', :aggregate_failures do
        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include(session_refused_message)
      end
    end

    context 'when the user cannot read the project' do
      let(:current_user) { create(:user) }

      it 'returns a not found error', :aggregate_failures do
        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include("Project '#{project.full_path}' not found or inaccessible")
      end
    end

    it_behaves_like 'an MCP tool that avoids N+1 queries' do
      def create_additional_records
        create(:ai_project_memory, project: project, user: user)
      end
    end
  end
end
