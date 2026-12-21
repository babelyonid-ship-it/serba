# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ProjectMemories::SaveService, :clean_gitlab_redis_rate_limiting,
  feature_category: :duo_agent_platform do
  include_context 'with project memory access'

  let(:replaces) { nil }
  let(:summary) { 'Use `--fail-fast` for large spec files' }
  let(:params) { { summary: summary, content: 'Large spec files time out locally.', replaces: replaces } }

  subject(:result) do
    described_class.new(project: project, current_user: current_user, access_token: access_token,
      params: params).execute
  end

  def memory
    result.payload[:memory]
  end

  def granular_token(*permissions)
    create(:granular_pat, user: user, boundary: ::Authz::Boundary.for(project), permissions: permissions)
  end

  it_behaves_like 'a project memory service that authorizes the caller', :create_ai_project_memory

  it 'saves a memory authored by the user', :aggregate_failures do
    expect { result }.to change { Ai::ProjectMemory.count }.by(1)
    expect(result).to be_success
    expect(memory).to have_attributes(
      project: project, user: user, summary: summary, confidential: false, source_workflow: nil
    )
  end

  context 'when a composite identity acts for the user in a session', :request_store do
    include_context 'with a composite identity acting for the user'

    let(:access_token) { bound_token(interactive_workflow) }

    it 'records the user as the author' do
      expect(memory.user).to eq(user)
    end
  end

  context 'when the token is bound to a session' do
    let(:workflow) { interactive_workflow }
    let(:access_token) { bound_token(workflow) }

    it 'records the session' do
      expect(memory.source_workflow).to eq(workflow)
    end
  end

  context 'when the memory is invalid' do
    let(:summary) { 'a' * (Ai::ProjectMemory::SUMMARY_MAX_LENGTH + 1) }

    it 'returns an invalid error', :aggregate_failures do
      expect { result }.not_to change { Ai::ProjectMemory.count }
      expect(result.reason).to eq(:invalid)
      expect(result.message).to include('Summary is too long')
    end
  end

  context 'when the caller is rate limited' do
    before do
      allow(::Gitlab::ApplicationRateLimiter).to receive(:throttled?)
        .with(:ai_project_memory_write, scope: { user: user, project: project }).and_return(true)
    end

    it 'does not save', :aggregate_failures do
      expect { result }.not_to change { Ai::ProjectMemory.count }
      expect(result.reason).to eq(:rate_limited)
    end
  end

  describe 'replacing memories' do
    let!(:first) { create(:ai_project_memory, project: project, user: user) }
    let!(:second) { create(:ai_project_memory, :confidential, project: project, user: user) }
    let(:replaces) { [first.opaque_id, second.opaque_id] }

    it 'deletes the replaced memories and keeps their confidentiality', :aggregate_failures do
      expect { result }.to change { Ai::ProjectMemory.count }.by(-1)
      expect(Ai::ProjectMemory.for_user_and_project(user, project)).to contain_exactly(memory)
      expect(memory.confidential).to be(true)
    end

    context 'when a replaced memory no longer exists' do
      let(:replaces) { [first.opaque_id, "#{non_existing_record_id}-0"] }

      it 'returns a conflict and changes nothing', :aggregate_failures do
        expect { result }.not_to change { Ai::ProjectMemory.count }
        expect(result.reason).to eq(:conflict)
      end
    end

    context 'with too many memories to replace' do
      let(:replaces) { Array.new(described_class::MAX_IDS + 1) { |i| "#{i}-0" } }

      it 'returns an invalid error', :aggregate_failures do
        expect { result }.not_to change { Ai::ProjectMemory.count }
        expect(result.reason).to eq(:invalid)
      end
    end

    context 'when a replaced memory belongs to another author' do
      let(:replaces) { [create(:ai_project_memory, project: project).opaque_id] }

      it { expect(result.reason).to eq(:conflict) }
    end

    context 'when the new memory is invalid' do
      let(:summary) { '' }

      it 'keeps the replaced memories' do
        expect { result }.not_to change { Ai::ProjectMemory.count }
      end
    end

    context 'when the session is autonomous' do
      let(:access_token) { bound_token(autonomous_workflow) }

      it 'refuses to replace', :aggregate_failures do
        expect { result }.not_to change { Ai::ProjectMemory.count }
        expect(result.reason).to eq(:forbidden)
        expect(result.message).to eq(s_('AiProjectMemory|Only interactive sessions can replace project memory.'))
      end
    end

    context 'when the user cannot delete project memory' do
      before do
        stub_ability(user, project, delete_ai_project_memory: false)
      end

      it 'refuses to replace', :aggregate_failures do
        expect { result }.not_to change { Ai::ProjectMemory.count }
        expect(result.reason).to eq(:forbidden)
      end
    end

    context 'with a fine-grained token that cannot delete' do
      let(:access_token) { granular_token(:create_ai_project_memory) }

      it 'refuses to replace', :aggregate_failures do
        expect { result }.not_to change { Ai::ProjectMemory.count }
        expect(result.reason).to eq(:forbidden)
        expect(result.message).to include('AI project memory: Delete')
      end
    end

    context 'with a fine-grained token that can delete' do
      let(:access_token) { granular_token(:create_ai_project_memory, :delete_ai_project_memory) }

      it { expect { result }.to change { Ai::ProjectMemory.count }.by(-1) }
    end
  end

  describe 'the cap' do
    let(:cap) { 2 }
    let!(:plan_limits) { create(:plan_limits, :default_plan, ai_project_memories_per_user: cap) }

    let!(:oldest) { create(:ai_project_memory, project: project, user: user, created_at: 2.days.ago) }
    let!(:newest) { create(:ai_project_memory, project: project, user: user, created_at: 1.day.ago) }

    before_all do
      create(:ai_project_memory, project: project)
    end

    it 'trims the oldest memories past the cap in an interactive session', :aggregate_failures do
      expect { result }.not_to change { Ai::ProjectMemory.count }
      expect(Ai::ProjectMemory.for_user_and_project(user, project)).to contain_exactly(newest, memory)
    end

    context 'when the session is autonomous' do
      let(:access_token) { bound_token(autonomous_workflow) }

      it 'rejects the save', :aggregate_failures do
        expect { result }.not_to change { Ai::ProjectMemory.count }
        expect(result.reason).to eq(:memory_full)
        expect(result.message).to eq(
          s_('AiProjectMemory|Project memory is full. Consolidate or delete entries in an interactive session.')
        )
      end

      context 'when the author is below the cap' do
        before do
          oldest.delete
        end

        it 'saves without deleting anything', :aggregate_failures do
          expect { result }.to change { Ai::ProjectMemory.count }.by(1)
          expect(Ai::ProjectMemory.for_user_and_project(user, project)).to contain_exactly(newest, memory)
        end
      end
    end

    context 'with a fine-grained token that cannot delete' do
      let(:access_token) { granular_token(:create_ai_project_memory) }

      it 'refuses the save instead of trimming', :aggregate_failures do
        expect { result }.not_to change { Ai::ProjectMemory.count }
        expect(result.reason).to eq(:forbidden)
      end
    end

    context 'with a fine-grained token that can delete' do
      let(:access_token) { granular_token(:create_ai_project_memory, :delete_ai_project_memory) }

      it { expect(result).to be_success }
    end

    context 'when the cap is turned off' do
      let(:cap) { 0 }

      it { expect { result }.to change { Ai::ProjectMemory.count }.by(1) }
    end
  end
end
