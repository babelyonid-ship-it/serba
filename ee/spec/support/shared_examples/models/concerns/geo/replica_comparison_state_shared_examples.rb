# frozen_string_literal: true

RSpec.shared_examples 'a replica comparison state' do |factory|
  include EE::GeoHelpers

  describe '#mark_replica_comparison_suspected!' do
    let(:state) { create(factory) } # rubocop:disable Rails/SaveBang -- FactoryBot create, not ActiveRecord
    let(:stale_state) { described_class.find(state.id) }

    it 'defaults to none' do
      expect(state).to be_replica_comparison_none
    end

    it 'moves a none row to suspected and returns true', :aggregate_failures do
      expect(state.mark_replica_comparison_suspected!).to be(true)
      expect(state.reload).to be_replica_comparison_suspected
    end

    it 'keeps the receiver in sync without a reload', :aggregate_failures do
      state.mark_replica_comparison_suspected!

      expect(state).to be_replica_comparison_suspected
      expect(state).not_to be_replica_comparison_state_changed
    end

    it 'returns false and keeps a disagreement written by another instance', :aggregate_failures do
      stale_state
      described_class.find(state.id).replica_comparison_disagreement!

      expect(stale_state).to be_replica_comparison_none
      expect(stale_state.mark_replica_comparison_suspected!).to be(false)
      expect(state.reload).to be_replica_comparison_disagreement
    end

    it 'returns false when another instance already marked the row suspected', :aggregate_failures do
      stale_state
      described_class.find(state.id).mark_replica_comparison_suspected!

      expect(stale_state).to be_replica_comparison_none
      expect(stale_state.mark_replica_comparison_suspected!).to be(false)
      expect(state.reload).to be_replica_comparison_suspected
    end

    it 'returns false for an already suspected row', :aggregate_failures do
      state.mark_replica_comparison_suspected!

      expect(state.mark_replica_comparison_suspected!).to be(false)
      expect(state.reload).to be_replica_comparison_suspected
    end

    it 'does not mark other rows', :aggregate_failures do
      other = create(factory) # rubocop:disable Rails/SaveBang -- FactoryBot create, not ActiveRecord

      state.mark_replica_comparison_suspected!

      expect(state.reload).to be_replica_comparison_suspected
      expect(other.reload).to be_replica_comparison_none
    end

    it 'returns false without querying for an unpersisted record' do
      state = build(factory)

      expect { expect(state.mark_replica_comparison_suspected!).to be(false) }
        .not_to make_queries_matching(/UPDATE/)
    end
  end

  context 'with replica comparison outcomes' do
    # Created before the primary node exists, because on a primary the owner record builds its own state.
    let!(:state) { create(factory) } # rubocop:disable Rails/SaveBang -- FactoryBot create, not ActiveRecord
    let!(:other_state) { create(factory) } # rubocop:disable Rails/SaveBang -- FactoryBot create, not ActiveRecord
    let(:primary) { create(:geo_node, :primary) }
    let(:cooldown) { primary.checksum_mismatch_self_heal_cooldown_minutes.minutes }

    before do
      stub_current_geo_node(primary)
    end

    describe '#claim_replica_comparison!' do
      it 'does not claim other rows', :aggregate_failures do
        expect(state.claim_replica_comparison!).to be(true)
        expect(other_state.reload.replica_compared_at).to be_nil
      end

      it 'claims a never compared row and sets the time without leaving it dirty', :aggregate_failures do
        expect(state.claim_replica_comparison!).to be(true)

        expect(state.replica_compared_at).to be_present
        expect(state).not_to be_changed
        expect(state.reload.replica_compared_at).to be_present
      end

      it 'does not claim inside the cooldown', :aggregate_failures do
        compared_at = (cooldown / 2).ago
        state.update_column(:replica_compared_at, compared_at)

        expect(state.claim_replica_comparison!).to be(false)
        expect(state.reload.replica_compared_at).to be_within(1.second).of(compared_at)
      end

      it 'claims after the cooldown', :aggregate_failures do
        state.update_column(:replica_compared_at, cooldown.ago - 1.minute)

        expect(state.claim_replica_comparison!).to be(true)
        expect(state.reload.replica_compared_at).to be_within(1.minute).of(Time.current)
      end

      it 'returns false when a stale instance is behind a claim made inside the cooldown', :aggregate_failures do
        stale_state = described_class.find(state.id)

        expect(state.claim_replica_comparison!).to be(true)
        expect(stale_state.replica_compared_at).to be_nil
        expect(stale_state.claim_replica_comparison!).to be(false)
      end

      it 'returns false for an unpersisted record' do
        expect(build(factory).claim_replica_comparison!).to be(false)
      end

      context 'with force: true' do
        let(:window) { state.replica_comparison_in_flight_window }

        it 'claims inside the cooldown but outside the in-flight window', :aggregate_failures do
          state.update_column(:replica_compared_at, (window + 10.seconds).ago)

          expect(state.claim_replica_comparison!(force: true)).to be(true)
          expect(state.reload.replica_compared_at).to be_within(1.minute).of(Time.current)
        end

        it 'refuses inside the in-flight window', :aggregate_failures do
          compared_at = (window / 2).seconds.ago
          state.update_column(:replica_compared_at, compared_at)

          expect(state.claim_replica_comparison!(force: true)).to be(false)
          expect(state.reload.replica_compared_at).to be_within(1.second).of(compared_at)
        end

        it 'claims a never compared row' do
          expect(state.claim_replica_comparison!(force: true)).to be(true)
        end
      end
    end

    describe '#replica_comparison_in_flight_window' do
      it 'is four times the Gitaly fast timeout' do
        expect(state.replica_comparison_in_flight_window).to eq(4 * Gitlab::GitalyClient.fast_timeout)
      end
    end

    describe '#replica_comparison_in_flight?' do
      it 'is false for a never compared row' do
        expect(state).not_to be_replica_comparison_in_flight
      end

      it 'is true inside the in-flight window' do
        state.replica_compared_at = 1.second.ago

        expect(state).to be_replica_comparison_in_flight
      end

      it 'is false after the in-flight window' do
        state.replica_compared_at = (state.replica_comparison_in_flight_window + 10.seconds).ago

        expect(state).not_to be_replica_comparison_in_flight
      end
    end

    describe '#clear_suspected_replica_comparison!' do
      it 'clears a suspected row, resets the count and updates the receiver', :aggregate_failures do
        state.update_columns(replica_comparison_state: :suspected, replica_comparison_incomplete_count: 2)

        expect(state.clear_suspected_replica_comparison!).to be(true)

        expect(state).to be_replica_comparison_none
        expect(state.replica_comparison_incomplete_count).to eq(0)
        expect(state).not_to be_changed
        expect(state.reload).to be_replica_comparison_none
        expect(state.replica_comparison_incomplete_count).to eq(0)
      end

      %i[disagreement none].each do |comparison_state|
        it "returns false and leaves a #{comparison_state} row written by another instance", :aggregate_failures do
          state.update_columns(replica_comparison_state: :suspected)
          described_class.where(described_class.primary_key => state.id)
            .update_all(replica_comparison_state: comparison_state, replica_comparison_incomplete_count: 1)

          expect(state.clear_suspected_replica_comparison!).to be(false)

          expect(state).to be_replica_comparison_suspected
          expect(state.reload.replica_comparison_state).to eq(comparison_state.to_s)
          expect(state.replica_comparison_incomplete_count).to eq(1)
        end
      end

      it 'does not clear other rows', :aggregate_failures do
        state.update_columns(replica_comparison_state: :suspected)
        other_state.update_columns(replica_comparison_state: :suspected)

        state.clear_suspected_replica_comparison!

        expect(other_state.reload).to be_replica_comparison_suspected
      end

      it 'returns false for an unpersisted record' do
        expect(build(factory).clear_suspected_replica_comparison!).to be(false)
      end
    end

    describe '#reload_replica_comparison!' do
      let(:written_at) { 3.minutes.ago }

      it 'picks up values written by another instance', :aggregate_failures do
        described_class.where(described_class.primary_key => state.id).update_all(
          replica_comparison_state: :disagreement,
          replica_comparison_incomplete_count: 2,
          replica_compared_at: written_at
        )

        expect(state).to be_replica_comparison_none

        state.reload_replica_comparison!

        expect(state).to be_replica_comparison_disagreement
        expect(state.replica_comparison_incomplete_count).to eq(2)
        expect(state.replica_compared_at).to be_within(1.second).of(written_at)
        expect(state).not_to be_changed
      end

      it 'ignores other rows' do
        described_class.where(described_class.primary_key => other_state.id)
          .update_all(replica_comparison_state: :suspected)

        state.reload_replica_comparison!

        expect(state).to be_replica_comparison_none
      end

      it 'leaves the receiver unchanged when the row no longer exists', :aggregate_failures do
        state.update_columns(replica_comparison_state: :suspected, replica_comparison_incomplete_count: 1)
        described_class.where(described_class.primary_key => state.id).delete_all

        expect { state.reload_replica_comparison! }.not_to raise_error
        expect(state).to be_replica_comparison_suspected
        expect(state.replica_comparison_incomplete_count).to eq(1)
      end
    end

    describe '#record_replica_agreement!' do
      it 'persists state none with a zero incomplete count', :aggregate_failures do
        state.update_columns(replica_comparison_state: :suspected, replica_comparison_incomplete_count: 2)

        state.record_replica_agreement!

        expect(state.reload).to be_replica_comparison_none
        expect(state.replica_comparison_incomplete_count).to eq(0)
      end
    end

    describe '#record_replica_disagreement!' do
      it 'persists state disagreement with a zero incomplete count', :aggregate_failures do
        state.update_columns(replica_comparison_state: :suspected, replica_comparison_incomplete_count: 2)

        state.record_replica_disagreement!

        expect(state.reload).to be_replica_comparison_disagreement
        expect(state.replica_comparison_incomplete_count).to eq(0)
      end
    end

    describe '#record_incomplete_replica_comparison!' do
      before do
        state.update_column(:replica_comparison_state, :suspected)
      end

      it 'increments the persisted count and keeps the mark', :aggregate_failures do
        state.record_incomplete_replica_comparison!

        expect(state.reload).to be_replica_comparison_suspected
        expect(state.replica_comparison_incomplete_count).to eq(1)
      end

      it 'clears the mark and the count when the maximum is reached', :aggregate_failures do
        (Geo::ReplicaComparisonState::MAX_INCOMPLETE_REPLICA_COMPARISONS - 1).times do
          state.record_incomplete_replica_comparison!
        end

        expect(state.reload).to be_replica_comparison_suspected

        state.record_incomplete_replica_comparison!

        expect(state.reload).to be_replica_comparison_none
        expect(state.replica_comparison_incomplete_count).to eq(0)
      end
    end

    describe '#clear_replica_comparison!' do
      it 'persists state none with a zero incomplete count', :aggregate_failures do
        state.update_columns(replica_comparison_state: :disagreement, replica_comparison_incomplete_count: 1)

        state.clear_replica_comparison!

        expect(state.reload).to be_replica_comparison_none
        expect(state.replica_comparison_incomplete_count).to eq(0)
      end
    end

    describe '#replica_comparison_cooldown' do
      it 'uses the current node cooldown minutes' do
        primary.checksum_mismatch_self_heal_cooldown_minutes = 15

        expect(state.replica_comparison_cooldown).to eq(15.minutes)
      end
    end

    describe '#before_verification_failed' do
      let(:compared_at) { Time.current }

      def fail_verification
        state.update_columns(verification_state: Geo::VerificationState::VERIFICATION_STATE_VALUES[:verification_started])
        state.verification_failure = 'boom'
        state.verification_failed!
        state.reload
      end

      context 'when the row is in disagreement' do
        before do
          state.update_columns(replica_comparison_state: :disagreement, replica_compared_at: compared_at)
        end

        it 'does not retry before the end of the cooldown' do
          fail_verification

          expect(state.verification_retry_at).to be >= state.replica_compared_at + cooldown
        end

        it 'keeps a later backoff time' do
          state.update_column(:verification_retry_count, 20)

          fail_verification

          expect(state.verification_retry_at).to be > state.replica_compared_at + cooldown
        end
      end

      %i[none suspected].each do |comparison_state|
        context "when the row is #{comparison_state}" do
          before do
            state.update_columns(replica_comparison_state: comparison_state, replica_compared_at: compared_at)
          end

          it 'keeps the backoff time' do
            fail_verification

            expect(state.verification_retry_at).to be < state.replica_compared_at + cooldown
          end
        end
      end

      context 'when the flag is disabled' do
        before do
          stub_feature_flags(geo_replica_checksum_comparison: false)
          state.update_columns(replica_comparison_state: :disagreement, replica_compared_at: compared_at)
        end

        it 'keeps the backoff time' do
          fail_verification

          expect(state.verification_retry_at).to be < state.replica_compared_at + cooldown
        end
      end
    end
  end
end
