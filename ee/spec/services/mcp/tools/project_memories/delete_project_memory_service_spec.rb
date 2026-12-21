# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::ProjectMemories::DeleteProjectMemoryService, feature_category: :mcp_server do
  include_context 'with project memory access'

  let_it_be(:memory) { create(:ai_project_memory, project: project, user: user) }

  let(:service) { described_class.new(name: 'delete_project_memory') }
  let(:arguments) { { project_id: project.full_path, memory_id: memory.opaque_id } }

  subject(:result) { service.execute(params: { arguments: arguments }) }

  before do
    service.set_cred(current_user: current_user, access_token: access_token)
  end

  describe 'class configuration' do
    it 'is registered as an EE GraphQL tool' do
      expect(::EE::Mcp::Tools::Manager::EE_GRAPHQL_TOOLS).to include('delete_project_memory' => described_class)
    end

    it 'locks the input schema' do
      expect(described_class.version_metadata('0.1.0')[:input_schema]).to eq({
        type: 'object',
        required: %w[project_id memory_id],
        properties: {
          project_id: {
            type: 'string',
            description: 'ID or full path of the project, for example gitlab-org/gitlab.'
          },
          memory_id: {
            type: 'string',
            description: 'Opaque ID of the entry, as returned by list_project_memories.'
          }
        }
      })
    end
  end

  describe '#execute' do
    it 'deletes the entry', :aggregate_failures do
      expect(result[:isError]).to be(false)
      expect(Ai::ProjectMemory.with_opaque_ids(memory.opaque_id)).to be_empty
    end

    context 'with the ID of an entry that does not exist' do
      let(:arguments) { { project_id: project.full_path, memory_id: "#{non_existing_record_id}-0" } }

      it 'returns a not found error', :aggregate_failures do
        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('Memory not found.')
      end
    end

    context 'when the token is bound to an autonomous session' do
      let(:access_token) do
        create(:oauth_access_token, user: user,
          scopes: [:ai_workflows, :mcp, "duo_workflow:#{autonomous_workflow.id}"])
      end

      it 'returns the error and keeps the entry', :aggregate_failures do
        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('Only interactive sessions can delete project memory.')
        expect(Ai::ProjectMemory.with_opaque_ids(memory.opaque_id)).to be_present
      end
    end

    context 'when project memory is not available for the project' do
      before do
        stub_feature_flags(project_memory: false)
      end

      it 'returns the access error and keeps the entry', :aggregate_failures do
        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include(no_access_message)
        expect(Ai::ProjectMemory.with_opaque_ids(memory.opaque_id)).to be_present
      end
    end
  end
end
