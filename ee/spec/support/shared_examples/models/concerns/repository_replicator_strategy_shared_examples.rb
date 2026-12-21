# frozen_string_literal: true

# Include these shared examples in specs of Replicators that include
# RepositoryReplicatorStrategy.
#
# Required let variables:
#
# - model_record: A valid, unpersisted instance of the model class. Or a valid,
#                 persisted instance of the model class in a not-yet loaded let
#                 variable (so we can trigger creation).
#
RSpec.shared_examples 'a repository replicator' do
  include EE::GeoHelpers

  let_it_be(:primary, freeze: false) { create(:geo_node, :primary) }
  let_it_be(:secondary, freeze: false) { create(:geo_node) }

  let(:housekeeping_model_record) { model_record }

  subject(:replicator) { model_record.replicator }

  before do
    stub_current_geo_node(primary)
  end

  it_behaves_like 'a replicator' do
    let_it_be(:event_name, freeze: false) { ::Geo::ReplicatorEvents::EVENT_UPDATED }
  end

  it_behaves_like 'a verifiable replicator'

  # This could be included in each model's spec, but including it here is DRYer.
  include_examples 'a replicable model' do
    let(:replicator_class) { described_class }
  end

  describe '#geo_handle_after_update' do
    context 'on a Geo primary' do
      before do
        stub_current_geo_node(primary)
      end

      it 'creates a Geo::Event' do
        model_record

        expect do
          replicator.geo_handle_after_update
        end.to change { ::Geo::Event.count }.by(1)

        expect(::Geo::Event.last.attributes).to include(
          "replicable_name" => replicator.replicable_name,
          "event_name" => ::Geo::ReplicatorEvents::EVENT_UPDATED,
          "payload" => {
            "model_record_id" => replicator.model_record.id,
            "correlation_id" => an_instance_of(String)
          }
        )
      end

      it 'calls #after_verifiable_update' do
        expect(replicator).to receive(:after_verifiable_update)

        replicator.geo_handle_after_update
      end

      context 'when replication feature flag is disabled' do
        before do
          stub_feature_flags(replicator.replication_enabled_feature_key => false)
        end

        it 'does not publish' do
          expect do
            replicator.geo_handle_after_update
          end.not_to change { ::Geo::Event.where("replicable_name" => replicator.replicable_name).count }
        end
      end
    end

    context 'on a Geo secondary' do
      before do
        stub_current_geo_node(secondary)
      end

      it 'does not create an event' do
        expect do
          replicator.geo_handle_after_update
        end.not_to change { ::Geo::Event.where("replicable_name" => replicator.replicable_name).count }
      end
    end
  end

  describe '#geo_handle_after_create' do
    context 'on a Geo primary' do
      before do
        stub_current_geo_node(primary)
      end

      it 'creates a Geo::Event' do
        model_record.save!

        expect do
          replicator.geo_handle_after_create
        end.to change { ::Geo::Event.count }.by(1)

        expect(::Geo::Event.last.attributes).to include(
          "replicable_name" => replicator.replicable_name,
          "event_name" => ::Geo::ReplicatorEvents::EVENT_CREATED,
          "payload" => {
            "model_record_id" => replicator.model_record.id,
            "correlation_id" => an_instance_of(String)
          }
        )
      end

      context 'when replication feature flag is disabled' do
        before do
          stub_feature_flags(replicator.replication_enabled_feature_key => false)
        end

        it 'does not publish' do
          expect do
            replicator.geo_handle_after_create
          end.not_to change { ::Geo::Event.where("replicable_name" => replicator.replicable_name).count }
        end
      end
    end

    context 'on a Geo secondary' do
      before do
        stub_current_geo_node(secondary)
      end

      it 'does not create an event' do
        expect do
          replicator.geo_handle_after_create
        end.not_to change { ::Geo::Event.where("replicable_name" => replicator.replicable_name).count }
      end
    end
  end

  describe '#geo_handle_after_destroy' do
    context 'on a Geo primary' do
      before do
        stub_current_geo_node(primary)
      end

      it 'creates a Geo::Event' do
        model_record

        expect do
          replicator.geo_handle_after_destroy
        end.to change { ::Geo::Event.count }.by(1)

        expect(::Geo::Event.last.attributes).to include(
          "replicable_name" => replicator.replicable_name, "event_name" => ::Geo::ReplicatorEvents::EVENT_DELETED)
        expect(::Geo::Event.last.payload).to include({ "model_record_id" => replicator.model_record.id })
      end

      context 'when replication feature flag is disabled' do
        before do
          stub_feature_flags("geo_#{replicator.replicable_name}_replication": false)
        end

        it 'does not publish' do
          expect do
            replicator.geo_handle_after_destroy
          end.not_to change { ::Geo::Event.where("replicable_name" => replicator.replicable_name).count }
        end
      end
    end

    context 'on a Geo secondary' do
      before do
        stub_current_geo_node(secondary)
      end

      it 'does not create an event' do
        expect do
          replicator.geo_handle_after_destroy
        end.not_to change { ::Geo::Event.where("replicable_name" => replicator.replicable_name).count }
      end
    end
  end

  describe 'updated event consumption' do
    before do
      model_record.save!
    end

    context 'in replicables_for_current_secondary list' do
      it 'runs Geo::FrameworkRepositorySyncService service' do
        allow(replicator).to receive(:in_replicables_for_current_secondary?).and_return(true)
        sync_service = double

        expect(sync_service).to receive(:execute)
        expect(::Geo::FrameworkRepositorySyncService)
          .to receive(:new).with(replicator)
                .and_return(sync_service)

        replicator.consume(::Geo::ReplicatorEvents::EVENT_UPDATED)
      end
    end

    context 'not in replicables_for_current_secondary list' do
      it 'does not run Geo::FrameworkRepositorySyncService service' do
        allow(replicator).to receive(:in_replicables_for_current_secondary?).and_return(false)

        expect(::Geo::FrameworkRepositorySyncService)
          .not_to receive(:new)

        replicator.consume(::Geo::ReplicatorEvents::EVENT_UPDATED)
      end
    end

    context 'when a sync is currently running' do
      let(:registry) { replicator.registry }

      it 'moves registry state to pending' do
        registry.start!

        # sync no-op, as if the lease is already taken
        allow(replicator).to receive(:sync_repository)

        expect do
          replicator.consume(::Geo::ReplicatorEvents::EVENT_UPDATED)
        end.to change { registry.reload.pending? }.from(false).to(true)
      end
    end
  end

  describe 'deleted event consumption' do
    it 'runs Geo::RepositoryRegistryRemovalService service' do
      model_record.save!

      sync_service = double

      expect(sync_service).to receive(:execute)

      expect(Geo::RepositoryRegistryRemovalService)
        .to receive(:new).with(replicator, {})
              .and_return(sync_service)

      replicator.consume(::Geo::ReplicatorEvents::EVENT_DELETED)
    end
  end

  describe '.housekeeping_enabled?' do
    it 'is implemented' do
      expect(replicator.class.housekeeping_enabled?).to be_in([true, false])
    end
  end

  describe '#housekeeping_model_record' do
    it 'is implemented' do
      expect(replicator.housekeeping_model_record).to eq(housekeeping_model_record)
    end
  end

  describe '#after_verifiable_update' do
    using RSpec::Parameterized::TableSyntax

    where(:verification_enabled, :immutable, :checksum, :checksummable, :expect_verify_async) do
      true  | true  | nil      | true  | true
      true  | true  | nil      | false | false
      true  | true  | 'abc123' | true  | false
      true  | true  | 'abc123' | false | false
      true  | false | nil      | true  | true
      true  | false | nil      | false | false
      true  | false | 'abc123' | true  | true
      true  | false | 'abc123' | false | false
      false | true  | nil      | true  | false
      false | true  | nil      | false | false
      false | true  | 'abc123' | true  | false
      false | true  | 'abc123' | false | false
      false | false | nil      | true  | false
      false | false | nil      | false | false
      false | false | 'abc123' | true  | false
      false | false | 'abc123' | false | false
    end

    with_them do
      before do
        allow(described_class).to receive(:verification_enabled?).and_return(verification_enabled)
        allow(replicator).to receive_messages(
          immutable?: immutable,
          primary_checksum: checksum,
          checksummable?: checksummable
        )
      end

      it 'calls verify_async only if needed' do
        if expect_verify_async
          expect(replicator).to receive(:verify_async)
        else
          expect(replicator).not_to receive(:verify_async)
        end

        replicator.after_verifiable_update
      end
    end
  end

  describe '#model' do
    let(:invoke_model) { replicator.class.model }

    it 'is implemented' do
      expect do
        invoke_model
      end.not_to raise_error
    end

    it 'is a Class' do
      expect(invoke_model).to be_a(Class)
    end
  end

  describe '#calculate_checksum' do
    let(:repository) { replicator.repository }
    let(:state) { model_record.verification_state_object }
    let(:cooldown) { primary.checksum_mismatch_self_heal_cooldown_minutes.minutes }
    let(:max_incomplete) { Geo::ReplicaComparisonState::MAX_INCOMPLETE_REPLICA_COMPARISONS }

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

    def stub_replicas(*checksums)
      response = Gitaly::RepositoryReplicasResponse.new(
        primary: details('primary', checksums.first),
        replicas: checksums.drop(1).each_with_index.map { |checksum, i| details("replica-#{i}", checksum) }
      )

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

    before do
      model_record.save!
      allow(replicator).to receive(:repository).and_return(repository)
      allow(repository).to receive(:checksum).and_return('single')
    end

    shared_examples 'a checksum calculated without a replica comparison' do
      it 'returns the single checksum without calling Praefect', :aggregate_failures do
        expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

        expect(replicator.calculate_checksum).to eq('single')
      end
    end

    context 'when the repository is not marked' do
      it_behaves_like 'a checksum calculated without a replica comparison'

      it 'runs no query once the state is loaded' do
        replicator.model_record.verification_state_object

        expect { replicator.calculate_checksum }.not_to make_queries
      end
    end

    context 'when the flag is disabled' do
      before do
        stub_feature_flags(geo_replica_checksum_comparison: false)
        mark(:disagreement)
      end

      it_behaves_like 'a checksum calculated without a replica comparison'
    end

    context 'on a Geo secondary' do
      before do
        mark(:suspected)
        stub_current_geo_node(secondary)
      end

      it_behaves_like 'a checksum calculated without a replica comparison'
    end

    context 'when the repository is suspected' do
      before do
        mark(:suspected)
      end

      context 'when all replicas agree' do
        before do
          stub_replicas('agreed', 'agreed')
        end

        it 'returns the agreed checksum and clears the mark', :aggregate_failures do
          expect(replicator.calculate_checksum).to eq('agreed')
          expect(state.reload).to be_replica_comparison_none
        end
      end

      context 'when the replicas disagree' do
        before do
          stub_replicas('one', 'two')
        end

        it 'raises and records the disagreement', :aggregate_failures do
          expect { replicator.calculate_checksum }
            .to raise_error(Geo::ReplicaChecksumComparisonService::DisagreementError, 'Replica checksums disagree')

          expect(state.reload).to be_replica_comparison_disagreement
        end
      end

      context 'when the comparison is inside the cooldown' do
        before do
          mark(:suspected, compared_at: Time.current)
        end

        it_behaves_like 'a checksum calculated without a replica comparison'

        it 'keeps the mark' do
          replicator.calculate_checksum

          expect(state.reload).to be_replica_comparison_suspected
        end
      end

      context 'when the comparison is incomplete' do
        before do
          stub_replicas('one', '')
        end

        it 'returns the single checksum and counts the attempt', :aggregate_failures do
          expect(replicator.calculate_checksum).to eq('single')

          expect(state.reload).to be_replica_comparison_suspected
          expect(state.replica_comparison_incomplete_count).to eq(1)
        end

        it 'clears the mark on the last allowed attempt', :aggregate_failures do
          state.update_column(:replica_comparison_incomplete_count, max_incomplete - 1)

          expect(replicator.calculate_checksum).to eq('single')

          expect(state.reload).to be_replica_comparison_none
          expect(state.replica_comparison_incomplete_count).to eq(0)
        end
      end

      context 'when the comparison times out' do
        before do
          stub_replicas_error(GRPC::DeadlineExceeded.new)
        end

        it 'returns the single checksum and counts the attempt', :aggregate_failures do
          expect(replicator.calculate_checksum).to eq('single')

          expect(state.reload.replica_comparison_incomplete_count).to eq(1)
        end
      end

      context 'when Praefect is not in use' do
        before do
          stub_replicas_error(GRPC::Unimplemented.new)
        end

        it 'clears the mark and returns the single checksum', :aggregate_failures do
          expect(replicator.calculate_checksum).to eq('single')

          expect(state.reload).to be_replica_comparison_none
        end
      end

      it 'counts the fallback when a single checksum is stored' do
        stub_replicas('one', '')
        counter = instance_double(Prometheus::Client::Counter, increment: nil)
        allow(Gitlab::Metrics).to receive(:counter).and_call_original
        allow(Gitlab::Metrics).to receive(:counter)
          .with(:geo_replica_checksum_comparison_fallbacks_total, anything).and_return(counter)

        replicator.calculate_checksum

        expect(counter).to have_received(:increment).with(replicable_name: replicator.replicable_name)
      end
    end

    context 'when the repository is in disagreement' do
      context 'when the comparison is inside the cooldown' do
        before do
          mark(:disagreement, compared_at: Time.current)
        end

        it 'raises without calling Praefect', :aggregate_failures do
          expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

          expect { replicator.calculate_checksum }
            .to raise_error(Geo::ReplicaChecksumComparisonService::DisagreementError)
        end
      end

      context 'when the comparison is incomplete after the cooldown' do
        before do
          mark(:disagreement, compared_at: cooldown.ago - 1.minute)
          state.update_column(:replica_comparison_incomplete_count, 1)
          stub_replicas('one', '')
        end

        it 'raises and keeps the incomplete count', :aggregate_failures do
          expect { replicator.calculate_checksum }
            .to raise_error(Geo::ReplicaChecksumComparisonService::DisagreementError)

          expect(state.reload).to be_replica_comparison_disagreement
          expect(state.replica_comparison_incomplete_count).to eq(1)
        end
      end

      context 'when the replicas agree after the cooldown' do
        before do
          mark(:disagreement, compared_at: cooldown.ago - 1.minute)
          stub_replicas('agreed', 'agreed')
        end

        it 'returns the agreed checksum and clears the mark', :aggregate_failures do
          expect(replicator.calculate_checksum).to eq('agreed')
          expect(state.reload).to be_replica_comparison_none
        end
      end
    end

    context 'when the loaded state is stale' do
      let(:state_class) { state.class }

      def write_state(attributes)
        state_class.where(state_class.primary_key => state.id).update_all(attributes)
      end

      def stub_fallback_counter
        counter = instance_double(Prometheus::Client::Counter, increment: nil)
        allow(Gitlab::Metrics).to receive(:counter).and_call_original
        allow(Gitlab::Metrics).to receive(:counter)
          .with(:geo_replica_checksum_comparison_fallbacks_total, anything).and_return(counter)
        counter
      end

      context 'when another worker recorded a disagreement after it was loaded as suspected' do
        before do
          mark(:suspected)
          write_state(replica_comparison_state: :disagreement, replica_compared_at: Time.current)
        end

        it 'raises without calling Praefect or counting a fallback', :aggregate_failures do
          counter = stub_fallback_counter
          expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

          expect { replicator.calculate_checksum }
            .to raise_error(Geo::ReplicaChecksumComparisonService::DisagreementError)
          expect(counter).not_to have_received(:increment)
        end
      end

      context 'when another worker recorded agreement after it was loaded as disagreement' do
        before do
          mark(:disagreement, compared_at: Time.current)
          write_state(replica_comparison_state: :none)
        end

        it 'stores the single checksum without calling Praefect or counting a fallback', :aggregate_failures do
          counter = stub_fallback_counter
          expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

          expect(replicator.calculate_checksum).to eq('single')
          expect(counter).not_to have_received(:increment)
          expect(state.reload).to be_replica_comparison_none
        end
      end

      context 'when the row became a disagreement past the cooldown and the comparison times out' do
        before do
          mark(:suspected)
          write_state(replica_comparison_state: :disagreement, replica_compared_at: cooldown.ago - 1.minute)
          stub_replicas_error(GRPC::DeadlineExceeded.new)
        end

        it 'raises and keeps the disagreement and its count', :aggregate_failures do
          expect { replicator.calculate_checksum }
            .to raise_error(Geo::ReplicaChecksumComparisonService::DisagreementError)

          expect(state.reload).to be_replica_comparison_disagreement
          expect(state.replica_comparison_incomplete_count).to eq(0)
        end
      end

      context 'when the incomplete count was raised after it was loaded' do
        before do
          mark(:suspected)
          write_state(replica_comparison_incomplete_count: max_incomplete - 1)
          stub_replicas('one', '')
        end

        it 'counts from the persisted value and clears the mark at the maximum', :aggregate_failures do
          expect(state.replica_comparison_incomplete_count).to eq(0)

          expect(replicator.calculate_checksum).to eq('single')

          expect(state.reload).to be_replica_comparison_none
          expect(state.replica_comparison_incomplete_count).to eq(0)
        end
      end
    end

    context 'when the storage is known to be plain Gitaly' do
      let(:configured_storage) { 'plain_gitaly_storage' }

      def move_record_column_to_configured_storage
        stub_storage_settings(configured_storage => {})

        if model_record.respond_to?(:shard_id)
          model_record.update_columns(shard_id: Shard.by_name(configured_storage).id)
          model_record.association(:shard).reset
        else
          (model_record.try(:project) || model_record).update_column(:repository_storage, configured_storage)
        end
      end

      before do
        move_record_column_to_configured_storage
        mark(:suspected)
      end

      it 'skips the comparison of a suspected repository and clears the mark', :aggregate_failures do
        Gitlab::Geo::PlainGitalyStorageCache.write(configured_storage)

        expect(Gitlab::GitalyClient::PraefectInfoService).not_to receive(:new)

        expect(replicator.calculate_checksum).to eq('single')
        expect(state.reload).to be_replica_comparison_none
      end

      it 'does not skip the comparison when only another storage is cached', :aggregate_failures do
        Gitlab::Geo::PlainGitalyStorageCache.write('default')
        stub_replicas('agreed', 'agreed')

        expect(replicator.calculate_checksum).to eq('agreed')
      end
    end

    describe '#force_replica_comparison' do
      it 'compares an unmarked repository', :aggregate_failures do
        stub_replicas('agreed', 'agreed')

        expect(replicator.force_replica_comparison).to eq(:agreed)
        expect(state.reload).to be_replica_comparison_none
      end
    end

    describe '#verify' do
      it 'stores the agreed checksum and clears the mark', :aggregate_failures do
        checksum = 'f' * 40
        mark(:suspected)
        stub_replicas(checksum, checksum)

        replicator.verify

        state.reload

        expect(state).to be_verification_succeeded
        expect(state.verification_checksum).to eq(checksum)
        expect(state).to be_replica_comparison_none
      end

      it 'records a first disagreement and does not retry before the end of the cooldown', :aggregate_failures do
        mark(:suspected)
        stub_replicas('one', 'two')

        replicator.verify

        state.reload

        expect(state).to be_verification_failed
        expect(state).to be_replica_comparison_disagreement
        expect(state.verification_retry_at).to be >= state.replica_compared_at + cooldown
      end

      it 'stays failed inside the cooldown and does not retry before its end', :aggregate_failures do
        mark(:disagreement, compared_at: Time.current)

        replicator.verify

        state.reload

        expect(state).to be_verification_failed
        expect(state.verification_failure).to eq('Error during verification: Replica checksums disagree')
        expect(state.verification_retry_at).to be >= state.replica_compared_at + cooldown
      end
    end
  end

  describe '#mutable?' do
    it 'is true' do
      expect(replicator.mutable?).to be(true)
    end
  end
end
