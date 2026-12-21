# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Search::Elastic::IndexInitialBulkCronWorker, feature_category: :global_search do
  let(:worker) { described_class.new }
  let(:shard_number) { 0 }
  let(:max_score) { 42 }

  before do
    stub_const("Elastic::ProcessBookkeepingService::SHARDS", [shard_number])
    stub_ee_application_setting(elasticsearch_indexing: true, elasticsearch_requeue_workers: true,
      elasticsearch_worker_number_of_shards: 1)
    allow(Search::ClusterHealthCheck::Elastic).to receive(:healthy?).and_return(true)
  end

  describe '#perform' do
    before do
      allow(::Elastic::ProcessInitialBookkeepingService).to receive(:max_score).and_return(max_score)
    end

    it "queues each shard with the shard's max score" do
      expect(described_class).to receive(:perform_async).with(shard_number, max_score)

      worker.perform
    end

    it 'only processes items at or below the max score it was queued with' do
      expect_next_instance_of(::Elastic::ProcessInitialBookkeepingService) do |service|
        expect(service).to receive(:execute).with(shards: [shard_number], max_scores: { shard_number => 7 })
      end

      worker.perform(shard_number, 7)
    end

    it 'requeues the worker with the current max score' do
      allow_next_instance_of(::Elastic::ProcessInitialBookkeepingService) do |service|
        allow(service).to receive(:execute).and_return([15, 0])
      end

      expect(described_class).to receive(:perform_in)
        .with(described_class::RESCHEDULE_INTERVAL, shard_number, max_score)

      worker.perform(shard_number, 7)
    end

    context 'when search_elastic_initial_bulk_index_max_score is disabled' do
      before do
        stub_feature_flags(search_elastic_initial_bulk_index_max_score: false)
      end

      it 'queues each shard without a max score' do
        expect(::Elastic::ProcessInitialBookkeepingService).not_to receive(:max_score)
        expect(described_class).to receive(:perform_async).with(shard_number)

        worker.perform
      end

      it 'requeues the worker without a max score' do
        allow_next_instance_of(::Elastic::ProcessInitialBookkeepingService) do |service|
          allow(service).to receive(:execute).and_return([15, 0])
        end

        expect(described_class).to receive(:perform_in).with(described_class::RESCHEDULE_INTERVAL, shard_number)

        worker.perform(shard_number)
      end
    end
  end

  describe 'replica reads', :database_replica, :clean_gitlab_redis_shared_state do
    def run_through_middleware(job)
      used_primary = nil
      allow_next_instance_of(::Elastic::ProcessInitialBookkeepingService) do |service|
        allow(service).to receive(:execute) do |**kwargs|
          used_primary = Gitlab::Database::LoadBalancing::SessionMap.current(ApplicationRecord.load_balancer)
            .use_primary?
          yield(kwargs)
          [0, 0]
        end
      end

      Gitlab::Database::LoadBalancing::SidekiqServerMiddleware.new.call(worker, job, 'default') do
        worker.perform(*job['args'])
      end

      used_primary
    end

    it 'does not process a ref queued after the job recorded its WAL location from a replica' do
      Sidekiq::Testing.fake! do
        worker.perform
        job = described_class.jobs.last
        expect(job['wal_locations']).to be_present
        expect(job['wal_location_sources'].values).to all(eq(Gitlab::Database::LoadBalancing::ROLE_PRIMARY.to_s))

        # A transfer queues its refs after the cron run enqueued the shard job.
        project = create(:project)
        # The write above pins the session to the primary, and this example is about reading from a replica.
        Gitlab::Database::LoadBalancing::SessionMap.clear_session
        ::Elastic::ProcessInitialBookkeepingService.track!(project)
        new_ref_score = ::Elastic::ProcessInitialBookkeepingService.max_score(shard_number)

        used_primary = run_through_middleware(job) do |kwargs|
          expect(kwargs[:max_scores][shard_number]).to be < new_ref_score
        end

        expect(used_primary).to be(false)
      end
    end

    it 'requeues on the primary, so the job records the primary WAL location' do
      allow_next_instance_of(::Elastic::ProcessInitialBookkeepingService) do |service|
        allow(service).to receive(:execute).and_return([15, 0])
      end

      Sidekiq::Testing.fake! do
        expect { worker.perform(shard_number, 7) }.to change { described_class.jobs.size }.by(1)
      end

      job = described_class.jobs.last
      expect(job['args']).to eq([shard_number, 0])
      expect(job['wal_location_sources']).to be_present
      expect(job['wal_location_sources'].values).to all(eq(Gitlab::Database::LoadBalancing::ROLE_PRIMARY.to_s))
    end

    it 'reads a batch without a max score from the primary, even with WAL locations' do
      Sidekiq::Testing.fake! do
        stub_feature_flags(search_elastic_initial_bulk_index_max_score: false)
        worker.perform
        job = described_class.jobs.last
        expect(job['args']).to eq([shard_number])
        expect(job['wal_locations']).to be_present

        stub_feature_flags(search_elastic_initial_bulk_index_max_score: true)

        expect(run_through_middleware(job) { |kwargs| expect(kwargs).not_to have_key(:max_scores) }).to be(true)
      end
    end
  end

  it_behaves_like 'worker with data consistency', described_class, data_consistency: :sticky
end
