# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ProjectMemories::GetService, feature_category: :duo_agent_platform do
  include_context 'with project memory access'

  let_it_be(:older) { create(:ai_project_memory, project: project, user: user, created_at: 2.days.ago) }
  let_it_be(:newer) { create(:ai_project_memory, project: project, user: user, created_at: 1.day.ago) }
  let_it_be(:other_author) { create(:ai_project_memory, project: project) }

  let(:ids) { [older.opaque_id, newer.opaque_id] }

  subject(:result) do
    described_class.new(project: project, current_user: current_user, access_token: access_token,
      params: { ids: ids }).execute
  end

  it_behaves_like 'a project memory service that authorizes the caller', :read_ai_project_memory

  it 'returns the requested memories, newest first', :aggregate_failures do
    expect(result).to be_success
    expect(result.payload[:memories]).to eq([newer, older])
  end

  context 'when the session is autonomous' do
    let(:access_token) { bound_token(autonomous_workflow) }

    it { expect(result.payload[:memories]).to eq([newer, older]) }
  end

  context 'when some IDs are not found' do
    let(:ids) { [newer.opaque_id, other_author.opaque_id, 'abc'] }

    it 'returns the memories found' do
      expect(result.payload[:memories]).to eq([newer])
    end
  end

  context 'when no ID is found' do
    let(:ids) { [other_author.opaque_id] }

    it 'returns not found', :aggregate_failures do
      expect(result).to be_error
      expect(result.reason).to eq(:not_found)
    end
  end

  context 'without IDs' do
    let(:ids) { [] }

    it 'returns an invalid error', :aggregate_failures do
      expect(result).to be_error
      expect(result.reason).to eq(:invalid)
    end
  end

  context 'with too many IDs' do
    let(:ids) { Array.new(described_class::MAX_IDS + 1) { |i| "#{i}-0" } }

    it 'returns an invalid error', :aggregate_failures do
      expect(result).to be_error
      expect(result.reason).to eq(:invalid)
      expect(result.message).to eq(format(s_('AiProjectMemory|Provide at most %{count} memory IDs.'), count: 50))
    end
  end
end
