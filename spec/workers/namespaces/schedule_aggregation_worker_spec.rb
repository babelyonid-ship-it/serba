# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Namespaces::ScheduleAggregationWorker, :clean_gitlab_redis_shared_state, feature_category: :source_code_management do
  let_it_be(:group) { create(:group) }

  subject(:worker) { described_class.new }

  describe '.schedule_for', :clean_gitlab_redis_queues_metadata do
    let_it_be(:subgroup) { create(:group, parent: group) }
    let_it_be(:project) { create(:project, group: group) }
    let_it_be(:subgroup_project) { create(:project, group: subgroup) }

    subject(:schedule) do
      described_class.schedule_for(project.namespace)
      described_class.schedule_for(subgroup_project.namespace)
    end

    it 'schedules one delayed job for the root namespace' do
      freeze_time do
        schedule

        expect(described_class.jobs).to contain_exactly(
          a_hash_including('args' => [group.id], 'at' => described_class::ROOT_DELAY.from_now.to_f)
        )
      end
    end

    it 'schedules a follow-up job for an update that arrives while a job runs' do
      described_class.schedule_for(group)
      job = described_class.jobs.sole
      described_class.clear

      Gitlab::SidekiqMiddleware::DuplicateJobs::Server.new.call(described_class.new, job, job['queue']) do
        described_class.schedule_for(group)
      end

      expect(described_class.jobs).to contain_exactly(a_hash_including('args' => [group.id], 'at' => be_present))
    end

    it 'schedules a delayed job for a personal namespace' do
      personal_namespace = create(:namespace)

      described_class.schedule_for(personal_namespace)

      expect(described_class.jobs).to contain_exactly(
        a_hash_including('args' => [personal_namespace.id], 'at' => be_present)
      )
    end

    it 'enqueues nothing without a namespace' do
      described_class.schedule_for(nil)

      expect(described_class.jobs).to be_empty
    end
  end

  context 'when group is the root ancestor' do
    context 'when aggregation schedule exists' do
      it 'does not create a new one' do
        stub_aggregation_schedule_statistics

        Namespace::AggregationSchedule.safe_find_or_create_by!(namespace_id: group.id)

        expect do
          worker.perform(group.id)
        end.not_to change { Namespace::AggregationSchedule.count }
      end
    end

    context 'when aggregation schedule does not exist' do
      it 'creates one' do
        stub_aggregation_schedule_statistics

        expect do
          worker.perform(group.id)
        end.to change { Namespace::AggregationSchedule.count }.by(1)

        expect(group.aggregation_schedule).to be_present
      end
    end
  end

  context 'when the namespace is a subgroup' do
    let_it_be(:subgroup) { create(:group, parent: group) }

    # @note Namespace.find_by_id reads through the find_namespaces_by_id SQL function, not the table.
    def namespaces_selects(recorder)
      recorder.log.grep(/SELECT.+FROM (?:"namespaces"|find_namespaces_by_id\(\d+\) AS namespaces)/)
    end

    context 'when the root already has a schedule' do
      before do
        Namespace::AggregationSchedule.insert({ namespace_id: group.id })
      end

      it 'does not load the root namespace or create a schedule', :aggregate_failures do
        recorder = ActiveRecord::QueryRecorder.new { worker.perform(subgroup.id) }

        expect(namespaces_selects(recorder).size).to eq(1)
        expect(recorder.log.grep(/SELECT.+FROM "namespace_aggregation_schedules"/).size).to eq(1)
        expect(Namespace::AggregationSchedule.pluck(:namespace_id)).to contain_exactly(group.id)
      end
    end

    context 'when the root has no schedule' do
      it 'creates one without loading the root namespace', :aggregate_failures do
        stub_aggregation_schedule_statistics

        recorder = ActiveRecord::QueryRecorder.new { worker.perform(subgroup.id) }

        expect(namespaces_selects(recorder).size).to eq(1)
        expect(Namespace::AggregationSchedule.pluck(:namespace_id)).to contain_exactly(group.id)
      end
    end

    context 'when traversal_ids is empty' do
      before do
        allow_next_found_instance_of(Group) do |namespace|
          allow(namespace).to receive(:traversal_ids).and_return([])
        end
      end

      it 'falls back to the root ancestor' do
        stub_aggregation_schedule_statistics

        worker.perform(subgroup.id)

        expect(Namespace::AggregationSchedule.pluck(:namespace_id)).to contain_exactly(group.id)
      end
    end
  end

  context 'when another job creates the schedule and a refresh removes it before the lookup' do
    it 'tracks the conflict instead of failing' do
      Namespace::AggregationSchedule.insert({ namespace_id: group.id })
      allow(Namespace::AggregationSchedule).to receive(:find_by).with({ namespace_id: group.id }).and_return(nil)

      expect(Gitlab::ErrorTracking).to receive(:track_exception).with(ActiveRecord::RecordNotUnique, anything)

      worker.perform(group.id)
    end
  end

  context 'when namespace does not exist' do
    it 'returns early' do
      expect { worker.perform(non_existing_record_id) }
        .not_to change { Namespace::AggregationSchedule.count }
    end
  end

  it_behaves_like 'an idempotent worker' do
    let(:job_args) { [group.id] }

    it 'creates a single aggregation schedule' do
      expect { worker.perform(*job_args) }
        .to change { Namespace::AggregationSchedule.count }.by(1)
      expect { worker.perform(*job_args) }
        .not_to change { Namespace::AggregationSchedule.count }
    end
  end

  def stub_aggregation_schedule_statistics
    # Namespace::Aggregations are deleted by
    # Namespace::AggregationSchedule::schedule_root_storage_statistics,
    # which is executed async. Stubing the service so instances are not deleted
    # while still running the specs.
    expect_next_instance_of(Namespace::AggregationSchedule) do |aggregation_schedule|
      expect(aggregation_schedule)
        .to receive(:schedule_root_storage_statistics)
    end
  end
end
