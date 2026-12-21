# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Geo::RepositoryReplicatorStrategy, :geo, feature_category: :geo_replication do
  include EE::GeoHelpers
  using RSpec::Parameterized::TableSyntax

  let_it_be(:primary) { create(:geo_node, :primary) }
  let_it_be(:secondary) { create(:geo_node) }
  let_it_be(:project, refind: true) { create(:project) }

  let(:replicator) { project.replicator }
  let(:repository) { replicator.repository }
  let(:state) { project.verification_state_object }
  let(:storage) { project.repository_storage }
  let(:cache) { Gitlab::Geo::PlainGitalyStorageCache }
  let(:cooldown) { primary.checksum_mismatch_self_heal_cooldown_minutes.minutes }
  let(:fallback_counter) { instance_double(Prometheus::Client::Counter, increment: nil) }

  def details(storage_name, checksum)
    Gitaly::RepositoryReplicasResponse::RepositoryDetails.new(
      repository: Gitaly::Repository.new(storage_name: storage_name),
      checksum: checksum
    )
  end

  def stub_metadata(copy_count)
    storages = ['primary', *Array.new(copy_count - 1) { |i| "replica-#{i}" }]

    Gitaly::GetRepositoryMetadataResponse.new(
      generation: 1,
      replicas: storages.map do |storage|
        Gitaly::GetRepositoryMetadataResponse::Replica.new(storage: storage, generation: 1, assigned: true)
      end
    )
  end

  def replicas_response(*checksums)
    Gitaly::RepositoryReplicasResponse.new(
      primary: details('primary', checksums.first),
      replicas: checksums.drop(1).each_with_index.map { |checksum, i| details("replica-#{i}", checksum) }
    )
  end

  def stub_replicas(*checksums)
    response = replicas_response(*checksums)

    allow_next_instance_of(Gitlab::GitalyClient::PraefectInfoService) do |service|
      allow(service).to receive_messages(replicas: response, repository_metadata: stub_metadata(checksums.size))
    end
  end

  def stub_replicas_error(error)
    allow_next_instance_of(Gitlab::GitalyClient::PraefectInfoService) do |service|
      allow(service).to receive(:replicas).and_raise(error)
      allow(service).to receive(:repository_metadata).and_return(stub_metadata(2))
    end
  end

  def mark(comparison_state, compared_at: nil)
    state.update_columns(replica_comparison_state: comparison_state, replica_compared_at: compared_at)
  end

  def seed_previous_checksum
    state.update_columns(
      verification_state: Geo::VerificationState::VERIFICATION_STATE_VALUES[:verification_succeeded],
      verification_checksum: 'previous'
    )
  end

  before do
    stub_current_geo_node(primary)
    state.save!
    allow(replicator).to receive(:repository).and_return(repository)
    allow(repository).to receive(:checksum).and_return('single')
    allow(Gitlab::Metrics).to receive(:counter).and_call_original
    allow(Gitlab::Metrics).to receive(:counter)
      .with(:geo_replica_checksum_comparison_fallbacks_total, anything).and_return(fallback_counter)
  end

  describe '#replica_comparison_storage' do
    it 'is the repository storage' do
      expect(replicator.replica_comparison_storage).to eq(repository.shard)
    end
  end

  describe '#calculate_checksum when the state has no replica comparison columns' do
    it 'returns the single checksum without claiming or calling Praefect', :aggregate_failures do
      mark(:suspected)
      allow(state).to receive(:respond_to?).and_call_original
      allow(state).to receive(:respond_to?).with(:replica_comparison_none?).and_return(false)

      expect(state).not_to receive(:claim_replica_comparison!)
      expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

      expect(replicator.calculate_checksum).to eq('single')
      expect(fallback_counter).not_to have_received(:increment)
    end
  end

  describe '#calculate_checksum with a plain Gitaly storage cached' do
    context 'when the repository is suspected' do
      before do
        mark(:suspected)
      end

      it 'skips the claim and the RPC, clears the mark and counts the fallback', :aggregate_failures do
        cache.write(storage)

        expect(state).not_to receive(:claim_replica_comparison!)
        expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

        expect(replicator.calculate_checksum).to eq('single')

        expect(state.reload).to be_replica_comparison_none
        expect(fallback_counter).to have_received(:increment).with(replicable_name: replicator.replicable_name)
      end

      it 'claims and calls the RPC when the storage is not cached', :aggregate_failures do
        stub_replicas('agreed', 'agreed')

        expect(state).to receive(:claim_replica_comparison!).and_call_original

        expect(replicator.calculate_checksum).to eq('agreed')
      end

      it 'looks the cache up by the replica comparison storage' do
        expect(cache).to receive(:cached?).with(replicator.replica_comparison_storage).and_return(true)

        replicator.calculate_checksum
      end
    end

    context 'when another process changed the row after it was loaded as suspected' do
      def write_state(attributes)
        state.class.where(state.class.primary_key => state.id).update_all(attributes)
      end

      before do
        mark(:suspected)
        cache.write(storage)
        write_state(replica_comparison_state: new_state, replica_compared_at: Time.current)
      end

      context 'with a recorded disagreement' do
        let(:new_state) { :disagreement }

        it 'raises, keeps the disagreement and counts no fallback', :aggregate_failures do
          expect(state).to be_replica_comparison_suspected
          expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

          expect { replicator.calculate_checksum }
            .to raise_error(Geo::ReplicaChecksumComparisonService::DisagreementError)

          expect(state.reload).to be_replica_comparison_disagreement
          expect(fallback_counter).not_to have_received(:increment)
        end
      end

      context 'with a recorded agreement' do
        let(:new_state) { :none }

        it 'returns the single checksum and counts no fallback', :aggregate_failures do
          expect(state).to be_replica_comparison_suspected
          expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

          expect(replicator.calculate_checksum).to eq('single')

          expect(state.reload).to be_replica_comparison_none
          expect(fallback_counter).not_to have_received(:increment)
        end
      end
    end

    context 'when the repository is in disagreement' do
      before do
        mark(:disagreement, compared_at: cooldown.ago - 1.minute)
        stub_replicas('one', 'two')
      end

      it 'ignores the cache and still calls the RPC', :aggregate_failures do
        cache.write(storage)

        expect(Gitlab::GitalyClient::PraefectInfoService).to receive(:new).and_call_original

        expect { replicator.calculate_checksum }
          .to raise_error(Geo::ReplicaChecksumComparisonService::DisagreementError)
      end

      it 'clears the disagreement when the replicas now agree despite the cache', :aggregate_failures do
        cache.write(storage)
        stub_replicas('agreed', 'agreed')

        expect(replicator.calculate_checksum).to eq('agreed')
        expect(state.reload).to be_replica_comparison_none
      end
    end

    it 'caches the storage when Praefect is not in use', :aggregate_failures do
      mark(:suspected)
      stub_replicas_error(GRPC::Unimplemented.new)

      expect(cache.cached?(storage)).to be(false)

      replicator.calculate_checksum

      expect(cache.cached?(storage)).to be(true)
    end

    it 'does not cache the storage when the comparison is incomplete', :aggregate_failures do
      mark(:suspected)
      stub_replicas('one', '')

      replicator.calculate_checksum

      expect(cache.cached?(storage)).to be(false)
    end
  end

  describe '#force_replica_comparison' do
    subject(:forced) { replicator.force_replica_comparison }

    let(:in_flight_window) { 4 * Gitlab::GitalyClient.fast_timeout }
    let(:inside_cooldown) { (in_flight_window + 10).seconds.ago }

    context 'with a comparison that ran' do
      where(:before_state, :comparison, :result, :after_state, :checksum, :cached_after, :fallback) do
        :none         | :agreed        | :agreed        | :none         | 'agreed' | false | false
        :suspected    | :agreed        | :agreed        | :none         | 'agreed' | false | false
        :disagreement | :agreed        | :agreed        | :none         | 'agreed' | false | false
        :none         | :disagreed     | :disagreed     | :disagreement | nil      | false | false
        :suspected    | :disagreed     | :disagreed     | :disagreement | nil      | false | false
        :disagreement | :disagreed     | :disagreed     | :disagreement | nil      | false | false
        :none         | :unimplemented | :unimplemented | :none         | 'single' | true  | false
        :suspected    | :unimplemented | :unimplemented | :none         | 'single' | true  | true
        :disagreement | :unimplemented | :unimplemented | :none         | 'single' | true  | true
        :none         | :incomplete    | :incomplete    | :none         | 'single' | false | false
        :suspected    | :incomplete    | :incomplete    | :suspected    | 'single' | false | true
        :disagreement | :incomplete    | :incomplete    | :disagreement | nil      | false | false
        :none         | :timed_out     | :timed_out     | :none         | 'single' | false | false
        :suspected    | :timed_out     | :timed_out     | :suspected    | 'single' | false | true
        :disagreement | :timed_out     | :timed_out     | :disagreement | nil      | false | false
      end

      with_them do
        before do
          mark(before_state, compared_at: inside_cooldown)
          seed_previous_checksum
          cache.write(storage) unless comparison == :unimplemented

          case comparison
          when :agreed then stub_replicas('agreed', 'agreed')
          when :disagreed then stub_replicas('one', 'two')
          when :unimplemented then stub_replicas_error(GRPC::Unimplemented.new)
          when :incomplete then stub_replicas('one', '')
          when :timed_out then stub_replicas_error(GRPC::DeadlineExceeded.new)
          end
        end

        it 'returns the result and leaves the expected state', :aggregate_failures do
          expect(forced).to eq(result)

          state.reload

          expect(state.replica_comparison_state).to eq(after_state.to_s)
          expect(cache.cached?(storage)).to eq(cached_after)
          expect(fallback_counter).to have_received(:increment).exactly(fallback ? 1 : 0).times
        end

        it 'stores the checksum the comparison allows' do
          forced

          expect(state.reload.verification_checksum).to eq(checksum)
        end
      end

      it 'counts an incomplete comparison of a suspected row', :aggregate_failures do
        mark(:suspected)
        stub_replicas('one', '')

        replicator.force_replica_comparison

        expect(state.reload.replica_comparison_incomplete_count).to eq(1)
      end

      it 'writes no count on an unmarked row', :aggregate_failures do
        mark(:none)
        stub_replicas('one', '')

        replicator.force_replica_comparison

        expect(state.reload.replica_comparison_incomplete_count).to eq(0)
      end
    end

    context 'when the cache is unavailable' do
      before do
        mark(:suspected, compared_at: inside_cooldown)
        seed_previous_checksum
      end

      it 'records an agreed comparison when the cache expiry fails', :aggregate_failures do
        stub_replicas('agreed', 'agreed')
        l2_cache = Gitlab::Geo.l2_cache
        allow(l2_cache).to receive(:expire).and_raise(Redis::CannotConnectError.new('down'))
        allow(Gitlab::Geo).to receive(:l2_cache).and_return(l2_cache)

        expect(forced).to eq(:agreed)

        state.reload

        expect(state.replica_comparison_state).to eq('none')
        expect(state.verification_checksum).to eq('agreed')
        expect(state.verification_succeeded?).to be(true)
      end

      it 'records an unimplemented comparison when the cache write fails', :aggregate_failures do
        stub_replicas_error(GRPC::Unimplemented.new)
        l2_cache = Gitlab::Geo.l2_cache
        allow(l2_cache).to receive(:write).and_call_original
        allow(l2_cache).to receive(:write)
          .with(a_string_matching(/\Areplica_comparison_plain_gitaly:/), any_args)
          .and_raise(Redis::CannotConnectError.new('down'))
        allow(Gitlab::Geo).to receive(:l2_cache).and_return(l2_cache)

        expect(forced).to eq(:unimplemented)

        state.reload

        expect(state.replica_comparison_state).to eq('none')
        expect(state.verification_checksum).to eq('single')
        expect(state.verification_succeeded?).to be(true)
      end
    end

    context 'when the comparison is inside the cooldown' do
      before do
        allow(primary).to receive(:checksum_mismatch_self_heal_cooldown_minutes).and_return(10)
        mark(:suspected, compared_at: inside_cooldown)
        stub_replicas('agreed', 'agreed')
      end

      it 'compares anyway and moves replica_compared_at forward', :aggregate_failures do
        previous = state.replica_compared_at

        expect(forced).to eq(:agreed)
        expect(state.reload.replica_compared_at).to be > previous
      end

      it 'claims with one update by primary key that refuses an in-flight comparison' do
        claim = /UPDATE "project_states" SET "replica_compared_at" = '[^']+' WHERE "project_states"."id" = #{state.id}/
        window = /"replica_compared_at" IS NULL OR "project_states"."replica_compared_at" <= '[^']+'\)/

        expect { forced }.to make_queries_matching(/#{claim.source} AND \(.*#{window.source}/, 1)
      end
    end

    context 'when a comparison started a few seconds ago' do
      before do
        allow(primary).to receive(:checksum_mismatch_self_heal_cooldown_minutes).and_return(10)
        mark(:suspected, compared_at: 5.seconds.ago)
        seed_previous_checksum
      end

      it 'returns :in_progress without calling Praefect or changing the state', :aggregate_failures do
        previous = state.reload.replica_compared_at

        expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

        expect(forced).to eq(:in_progress)

        state.reload

        expect(state).to be_verification_succeeded
        expect(state.verification_checksum).to eq('previous')
        expect(state).to be_replica_comparison_suspected
        expect(state.replica_compared_at).to eq(previous)
      end
    end

    context 'when a routine comparison is in flight' do
      it 'returns :in_progress to a forced comparison started meanwhile and keeps the routine result',
        :aggregate_failures do
        mark(:suspected)
        forced_result = nil

        allow_next_instance_of(Gitlab::GitalyClient::PraefectInfoService) do |service|
          allow(service).to receive(:repository_metadata).and_return(stub_metadata(2))
          allow(service).to receive(:replicas) do
            forced_result = Project.find(project.id).replicator.force_replica_comparison

            replicas_response('one', 'two')
          end
        end

        replicator.verify

        expect(forced_result).to eq(:in_progress)
        expect(state.reload).to be_replica_comparison_disagreement
        expect(state).to be_verification_failed
      end
    end

    context 'when the comparison fails the verification' do
      where(:before_state, :comparison) do
        :none         | :disagreed
        :disagreement | :disagreed
        :disagreement | :incomplete
        :disagreement | :timed_out
      end

      with_them do
        before do
          allow(primary).to receive(:checksum_mismatch_self_heal_cooldown_minutes).and_return(10)
          mark(before_state, compared_at: inside_cooldown)
          seed_previous_checksum

          case comparison
          when :disagreed then stub_replicas('one', 'two')
          when :incomplete then stub_replicas('one', '')
          when :timed_out then stub_replicas_error(GRPC::DeadlineExceeded.new)
          end
        end

        it 'fails the verification, clears the checksum and defers the retry by the cooldown', :aggregate_failures do
          forced

          state.reload

          expect(state).to be_verification_failed
          expect(state.verification_checksum).to be_nil
          expect(state.verification_failure).to eq('Error during verification: Replica checksums disagree')
          expect(state.verification_retry_at).to be >= state.replica_compared_at + cooldown
        end
      end
    end

    context 'with a shared L2 cache', :use_clean_rails_memory_store_caching, :request_store do
      it 'invalidates the cached storage for other processes too', :aggregate_failures do
        mark(:suspected)
        cache.write(storage)
        stub_replicas('agreed', 'agreed')

        expect(forced).to eq(:agreed)

        Gitlab::ProcessMemoryCache.cache_backend.clear

        expect(cache.cached?(storage)).to be(false)
      end
    end

    context 'when the state is suspected and the storage is cached' do
      before do
        mark(:suspected)
        cache.write(storage)
        stub_replicas('agreed', 'agreed')
      end

      it 'compares anyway', :aggregate_failures do
        expect(forced).to eq(:agreed)
        expect(state.reload).to be_replica_comparison_none
      end
    end

    context 'when a routine verification follows' do
      it 'does not call the RPC again inside the cooldown', :aggregate_failures do
        mark(:suspected)
        stub_replicas('one', '')

        expect(replicator.force_replica_comparison).to eq(:incomplete)

        expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

        replicator.verify

        expect(state.reload).to be_replica_comparison_suspected
      end

      it 'does not compare a clean row', :aggregate_failures do
        stub_replicas('agreed', 'agreed')
        replicator.force_replica_comparison

        expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

        replicator.verify
      end
    end

    context 'when the claim does not succeed' do
      before do
        allow(state).to receive(:claim_replica_comparison!).and_return(false)
      end

      it 'returns :in_progress without calling Praefect and counts no fallback for an unmarked row',
        :aggregate_failures do
        expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

        expect(forced).to eq(:in_progress)

        expect(state.reload).to be_replica_comparison_none
        expect(state).to be_verification_succeeded
        expect(state.verification_checksum).to eq('single')
        expect(fallback_counter).not_to have_received(:increment)
      end

      it 'counts one fallback for a suspected row', :aggregate_failures do
        mark(:suspected)

        expect(forced).to eq(:in_progress)

        expect(state.reload).to be_replica_comparison_suspected
        expect(state).to be_verification_succeeded
        expect(state.verification_checksum).to eq('single')
        expect(fallback_counter).to have_received(:increment).once.with(replicable_name: replicator.replicable_name)
      end

      it 'fails the verification and counts no fallback for a row in disagreement', :aggregate_failures do
        mark(:disagreement)

        expect(forced).to eq(:in_progress)

        expect(state.reload).to be_replica_comparison_disagreement
        expect(state).to be_verification_failed
        expect(state.verification_checksum).to be_nil
        expect(fallback_counter).not_to have_received(:increment)
      end
    end

    describe 'preconditions' do
      it 'raises on a site that is not the primary', :aggregate_failures do
        stub_current_geo_node(secondary)

        expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

        expect { forced }.to raise_error(
          Geo::ReplicaChecksumComparisonService::ForcedComparisonUnavailableError, /primary site/)
      end

      it 'raises when the feature flag is disabled', :aggregate_failures do
        stub_feature_flags(geo_replica_checksum_comparison: false)

        expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

        expect { forced }.to raise_error(
          Geo::ReplicaChecksumComparisonService::ForcedComparisonUnavailableError, /geo_replica_checksum_comparison/)
      end

      it 'raises when the state has no replica comparison columns', :aggregate_failures do
        allow(state).to receive(:respond_to?).and_call_original
        allow(state).to receive(:respond_to?).with(:replica_comparison_none?).and_return(false)

        expect { forced }.to raise_error(
          Geo::ReplicaChecksumComparisonService::ForcedComparisonUnavailableError, /replica comparison state/)
      end

      it 'runs on a primary with the flag enabled', :aggregate_failures do
        stub_replicas('agreed', 'agreed')

        expect(forced).to eq(:agreed)
      end
    end

    it 'does not leave the forced mode on for later verifications', :aggregate_failures do
      stub_replicas('agreed', 'agreed')
      replicator.force_replica_comparison

      mark(:none)

      expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

      replicator.verify
    end
  end
end
