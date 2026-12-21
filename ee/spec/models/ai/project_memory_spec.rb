# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ProjectMemory, feature_category: :duo_agent_platform do
  subject(:project_memory) { build(:ai_project_memory) }

  describe 'partitioning' do
    it 'is partitioned daily by created_at and keeps partitions for 30 days', :aggregate_failures do
      strategy = described_class.partitioning_strategy

      expect(strategy).to be_a(Gitlab::Database::Partitioning::Time::DailyStrategy)
      expect(strategy.partitioning_key).to eq(:created_at)
      expect(strategy.retain_for).to eq(30.days)
    end
  end

  describe 'associations' do
    it { is_expected.to belong_to(:project).required }
    it { is_expected.to belong_to(:user).required }
    it { is_expected.to belong_to(:source_workflow).class_name('Ai::DuoWorkflows::Workflow').optional }
  end

  describe 'validations' do
    it { is_expected.to be_valid }
    it { is_expected.to validate_presence_of(:summary) }
    it { is_expected.to validate_length_of(:summary).is_at_most(200) }
    it { is_expected.to validate_presence_of(:content) }
    it { is_expected.to validate_length_of(:content).is_at_most(2048) }
    it { is_expected.to allow_values(true, false).for(:confidential) }
    it { is_expected.not_to allow_value(nil).for(:confidential) }
  end

  describe 'defaults' do
    it 'is not confidential' do
      expect(described_class.new.confidential).to be(false)
    end
  end

  describe 'loose foreign keys' do
    context 'when the project is deleted' do
      it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_delete do
        let_it_be(:parent) { create(:project) }
        let_it_be(:model) { create(:ai_project_memory, project: parent) }
      end
    end

    context 'when the user is deleted' do
      it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_delete do
        let_it_be(:parent) { create(:user) }
        let_it_be(:model) { create(:ai_project_memory, user: parent) }
      end
    end

    context 'when the source workflow is deleted' do
      it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_delete do
        let_it_be(:parent) { create(:duo_workflows_workflow) }
        let_it_be(:model) { create(:ai_project_memory, source_workflow: parent) }

        let(:lfk_column) { :source_workflow_id }
      end
    end
  end

  describe 'scopes and lookups' do
    let_it_be(:project) { create(:project) }
    let_it_be(:user) { create(:user) }
    let_it_be(:oldest) { create(:ai_project_memory, project: project, user: user, created_at: 3.days.ago) }
    let_it_be(:middle) { create(:ai_project_memory, project: project, user: user, created_at: 2.days.ago) }
    let_it_be(:newest) { create(:ai_project_memory, project: project, user: user, created_at: 1.day.ago) }
    let_it_be(:other_author) { create(:ai_project_memory, project: project) }
    let_it_be(:other_project) { create(:ai_project_memory, user: user) }

    let(:authored) { described_class.for_user_and_project(user, project) }

    describe '.for_user_and_project and .order_by_created_at_desc' do
      it 'returns the author\'s rows in the project, newest first' do
        expect(authored.order_by_created_at_desc).to eq([newest, middle, oldest])
      end
    end

    describe '#opaque_id' do
      it 'joins the ID and created_at in epoch seconds' do
        expect(newest.opaque_id).to eq("#{newest.id}-#{newest.created_at.to_i}")
      end
    end

    describe '.with_opaque_ids' do
      it 'finds rows by opaque ID' do
        expect(authored.with_opaque_ids([oldest.opaque_id, newest.opaque_id])).to contain_exactly(oldest, newest)
      end

      it 'filters on created_at so each lookup reaches one partition' do
        expect(authored.with_opaque_ids([oldest.opaque_id]).to_sql).to include('"created_at" >=')
      end

      it 'ignores IDs with the wrong created_at, another author, or a malformed value' do
        ids = [
          "#{newest.id}-#{newest.created_at.to_i + 1}", other_author.opaque_id, 'abc', nil, newest.id.to_s,
          "#{newest.id}-99999999999999"
        ]

        expect(authored.with_opaque_ids(ids)).to be_empty
      end
    end

    describe '.beyond_newest' do
      it 'returns the rows past the newest count' do
        expect(authored.beyond_newest(1)).to contain_exactly(middle, oldest)
      end
    end

    describe '.without_future_partitions' do
      let_it_be(:future) { create(:ai_project_memory, project: project, user: user, created_at: 3.days.from_now) }

      it 'keeps rows up to tomorrow and skips future-dated rows' do
        expect(authored.without_future_partitions).to contain_exactly(oldest, middle, newest)
      end

      it 'bounds created_at, so the planner skips the empty future partitions' do
        expect(authored.without_future_partitions.to_sql).to include('"p_ai_project_memories"."created_at" <')
      end
    end
  end

  describe 'partition pruning' do
    let(:project_memory) { create(:ai_project_memory) }

    it 'reloads and deletes a row by its id and created_at', :aggregate_failures do
      project_memory

      recorder = ActiveRecord::QueryRecorder.new do
        project_memory.reload
        project_memory.destroy!
      end

      queries = recorder.log.grep(/\A(SELECT|DELETE) .*"p_ai_project_memories"/)

      expect(queries.size).to eq(2)
      expect(queries).to all(include('"created_at" ='))
    end
  end
end
