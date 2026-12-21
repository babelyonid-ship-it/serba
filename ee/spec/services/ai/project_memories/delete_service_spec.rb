# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ProjectMemories::DeleteService, :clean_gitlab_redis_rate_limiting,
  feature_category: :duo_agent_platform do
  include_context 'with project memory access'

  let_it_be(:other_author) { create(:ai_project_memory, project: project) }

  let!(:memory) { create(:ai_project_memory, project: project, user: user) }
  let(:id) { memory.opaque_id }

  subject(:result) do
    described_class.new(project: project, current_user: current_user, access_token: access_token,
      params: { id: id }).execute
  end

  it_behaves_like 'a project memory service that authorizes the caller', :delete_ai_project_memory

  it 'deletes the memory', :aggregate_failures do
    expect { result }.to change { Ai::ProjectMemory.count }.by(-1)
    expect(result).to be_success
    expect(Ai::ProjectMemory.exists?(memory.id)).to be(false)
  end

  context 'when the session is interactive' do
    let(:access_token) { bound_token(interactive_workflow) }

    it { expect { result }.to change { Ai::ProjectMemory.count }.by(-1) }
  end

  context 'when the session is autonomous' do
    let(:access_token) { bound_token(autonomous_workflow) }

    it 'refuses to delete', :aggregate_failures do
      expect { result }.not_to change { Ai::ProjectMemory.count }
      expect(result.reason).to eq(:forbidden)
      expect(result.message).to eq(s_('AiProjectMemory|Only interactive sessions can delete project memory.'))
    end
  end

  context 'when the memory belongs to another author' do
    let(:id) { other_author.opaque_id }

    it 'returns not found', :aggregate_failures do
      expect { result }.not_to change { Ai::ProjectMemory.count }
      expect(result.reason).to eq(:not_found)
    end
  end

  context 'when the ID is malformed' do
    let(:id) { memory.id.to_s }

    it { expect(result.reason).to eq(:not_found) }
  end

  context 'when several IDs are passed' do
    let(:id) { [memory.opaque_id, other_author.opaque_id] }

    it 'deletes nothing', :aggregate_failures do
      expect { result }.not_to change { Ai::ProjectMemory.count }
      expect(result.reason).to eq(:invalid)
      expect(result.message).to eq(s_('AiProjectMemory|Provide one memory ID.'))
    end
  end

  context 'when the caller is rate limited' do
    before do
      allow(::Gitlab::ApplicationRateLimiter).to receive(:throttled?)
        .with(:ai_project_memory_write, scope: { user: user, project: project }).and_return(true)
    end

    it 'does not delete', :aggregate_failures do
      expect { result }.not_to change { Ai::ProjectMemory.count }
      expect(result.reason).to eq(:rate_limited)
    end
  end
end
