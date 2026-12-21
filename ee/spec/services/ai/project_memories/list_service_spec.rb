# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ProjectMemories::ListService, feature_category: :duo_agent_platform do
  include_context 'with project memory access'

  let_it_be(:older) { create(:ai_project_memory, project: project, user: user, created_at: 2.days.ago) }
  let_it_be(:newer) { create(:ai_project_memory, project: project, user: user, created_at: 1.day.ago) }

  before_all do
    create(:ai_project_memory, project: project)
    create(:ai_project_memory, project: other_project, user: user)
  end

  subject(:result) do
    described_class.new(project: project, current_user: current_user, access_token: access_token).execute
  end

  it_behaves_like 'a project memory service that authorizes the caller', :read_ai_project_memory

  it 'returns the author\'s memories in the project, newest first', :aggregate_failures do
    expect(result).to be_success
    expect(result.payload[:memories]).to eq([newer, older])
  end

  it 'skips the future partitions' do
    expect(result.payload[:memories].to_sql).to include('"p_ai_project_memories"."created_at" <')
  end

  context 'when the session is autonomous' do
    let(:access_token) { bound_token(autonomous_workflow) }

    it 'returns the author\'s memories' do
      expect(result.payload[:memories]).to eq([newer, older])
    end
  end

  context 'when a composite identity acts for the user in a session', :request_store do
    include_context 'with a composite identity acting for the user'

    let(:access_token) { bound_token(interactive_workflow) }

    it 'returns the memories of the user it acts for' do
      expect(result.payload[:memories]).to eq([newer, older])
    end
  end
end
