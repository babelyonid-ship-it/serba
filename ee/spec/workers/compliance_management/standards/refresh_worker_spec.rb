# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ComplianceManagement::Standards::RefreshWorker, feature_category: :compliance_management do
  let_it_be(:worker) { described_class.new }
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, namespace: group) }
  let_it_be(:total_checks) { ComplianceManagement::Standards::RefreshWorker::TOTAL_STANDARDS_ADHERENCE_CHECKS }
  let(:job_args) do
    { 'group_id' => group_id, 'user_id' => user_id }
  end

  it 'deduplicates jobs until executed, including scheduled jobs', :aggregate_failures do
    expect(described_class.get_deduplicate_strategy).to eq(:until_executed)
    expect(described_class.get_deduplication_options).to include(including_scheduled: true)
  end

  describe '.idempotency_arguments' do
    it 'deduplicates refreshes of the same group by different users' do
      expect(described_class.idempotency_arguments([{ 'group_id' => 1, 'user_id' => 2 }]))
        .to eq(described_class.idempotency_arguments([{ 'group_id' => 1, 'user_id' => 3 }]))
    end

    it 'does not deduplicate refreshes of different groups' do
      expect(described_class.idempotency_arguments([{ 'group_id' => 1, 'user_id' => 2 }]))
        .not_to eq(described_class.idempotency_arguments([{ 'group_id' => 4, 'user_id' => 2 }]))
    end

    it 'returns non-hash arguments unchanged' do
      expect(described_class.idempotency_arguments([1])).to eq([1])
    end
  end

  describe '#perform' do
    context 'for non existent group' do
      let(:group_id) { non_existing_record_id }
      let(:user_id) { user.id }

      it 'does not enqueue standards adherence check workers' do
        expect(ComplianceManagement::StandardsAdherenceChecksTracker).not_to receive(:new)
        ComplianceManagement::Standards::RefreshWorker::STANDARDS_ADHERENCE_CHECK_WORKERS.each do |worker|
          expect(worker).not_to receive(:perform_async)
        end

        worker.perform(job_args)
      end
    end

    context 'when refresh worker was executed less than 24 hours ago', :clean_gitlab_redis_shared_state do
      let(:group_id) { group.id }
      let(:user_id) { user.id }

      before do
        Gitlab::Redis::SharedState.with do |redis|
          redis.hset("group:#{group_id}:progress_of_standards_adherence_checks", {
            'started_at' => Time.current.utc.to_s,
            'total_checks' => total_checks,
            'checks_completed' => 0
          })
        end
      end

      it 'does not enqueue standards adherence check workers' do
        expect_next_instance_of(ComplianceManagement::StandardsAdherenceChecksTracker, group_id) do |tracker|
          expect(tracker).to receive(:already_enqueued?).and_call_original
        end

        ComplianceManagement::Standards::RefreshWorker::STANDARDS_ADHERENCE_CHECK_WORKERS.each do |worker|
          expect(worker).not_to receive(:perform_async)
        end

        worker.perform(job_args)
      end
    end

    context 'when refresh worker was not executed less than 24 hours ago' do
      let(:user_id) { user.id }
      let(:group_id) { group.id }

      it 'enqueues standards adherence check workers', :aggregate_failures do
        expect_next_instance_of(ComplianceManagement::StandardsAdherenceChecksTracker, group_id) do |tracker|
          expect(tracker).to receive(:already_enqueued?).and_call_original
        end

        expect_next_instance_of(ComplianceManagement::StandardsAdherenceChecksTracker, group_id) do |tracker|
          expect(tracker).to receive(:track_progress).and_call_original
        end

        expect(ComplianceManagement::Standards::RefreshWorker::STANDARDS_ADHERENCE_CHECK_WORKERS)
          .to all receive(:perform_async).with(
            { 'group_id' => group_id, 'user_id' => user_id, 'track_progress' => true })

        worker.perform(job_args)
      end
    end

    context 'when refreshing a subgroup', :clean_gitlab_redis_shared_state do
      let_it_be(:subgroup) { create(:group, parent: group) }
      let_it_be(:sibling_subgroup) { create(:group, parent: group) }

      let(:group_id) { subgroup.id }
      let(:user_id) { user.id }

      def track_refresh(tracked_group)
        ComplianceManagement::StandardsAdherenceChecksTracker.new(tracked_group.id).track_progress(total_checks)
      end

      context 'when an ancestor refresh ran less than 24 hours ago' do
        before do
          track_refresh(group)
        end

        it 'does not enqueue standards adherence check workers' do
          ComplianceManagement::Standards::RefreshWorker::STANDARDS_ADHERENCE_CHECK_WORKERS.each do |worker|
            expect(worker).not_to receive(:perform_async)
          end

          worker.perform(job_args)
        end

        context 'when compliance_standards_refresh_ancestor_gate is disabled' do
          before do
            stub_feature_flags(compliance_standards_refresh_ancestor_gate: false)
          end

          it 'enqueues standards adherence check workers' do
            expect(ComplianceManagement::Standards::RefreshWorker::STANDARDS_ADHERENCE_CHECK_WORKERS)
              .to all receive(:perform_async)

            worker.perform(job_args)
          end
        end
      end

      context 'when a sibling subgroup refresh ran less than 24 hours ago' do
        before do
          track_refresh(sibling_subgroup)
        end

        it 'enqueues standards adherence check workers' do
          expect(ComplianceManagement::Standards::RefreshWorker::STANDARDS_ADHERENCE_CHECK_WORKERS)
            .to all receive(:perform_async)
            .with({ 'group_id' => subgroup.id, 'user_id' => user_id, 'track_progress' => true })

          worker.perform(job_args)
        end
      end
    end

    it 'includes all the adherence check workers' do
      expect(total_checks).to eq(Enums::Projects::ComplianceStandards::Adherence.check_name.count)
    end

    it_behaves_like 'an idempotent worker' do
      let(:user_id) { user.id }
      let(:group_id) { group.id }
    end
  end
end
