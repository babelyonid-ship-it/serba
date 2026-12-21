# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Geo::VerifiableModel, feature_category: :geo_replication do
  include ::EE::GeoHelpers

  context 'with a dummy model and its state table' do
    before_all do
      create_dummy_verifiable_model_tables
    end

    after(:all) do
      drop_dummy_verifiable_model_tables
    end

    before do
      stub_dummy_replicator_class(model_class: 'DummyVerifiableModel')
      stub_dummy_verifiable_model_class
    end

    subject { DummyVerifiableModel.new }

    describe '.verification_state_model_key' do
      it 'returns the primary key of the state model' do
        expect(subject.class.verification_state_model_key).to eq(DummyVerifiableModelState.primary_key)
      end
    end

    describe '.active_record_state_association' do
      it 'returns the association for the state table' do
        expect(subject.class.active_record_state_association.name).to eq(:dummy_verifiable_model_state)
      end
    end

    context 'when the model does not define its state class or state object' do
      let(:model_class) do
        Class.new(ApplicationRecord) do
          self.table_name = '_test_dummy_verifiable_models'

          include ::Geo::VerifiableModel
        end
      end

      it 'raises NotImplementedError from .verification_state_table_class' do
        expect { model_class.verification_state_table_class }.to raise_error(NotImplementedError)
      end

      it 'raises NotImplementedError from #verification_state_object' do
        expect { model_class.new.verification_state_object }.to raise_error(NotImplementedError)
      end
    end

    describe '#in_verifiables?' do
      it 'returns true when the verifiables scope includes the instance' do
        subject.save!

        expect(subject.in_verifiables?).to be(true)
      end

      it 'returns false when the verifiables scope does not include the instance' do
        expect(subject.in_verifiables?).to be(false)
      end
    end

    describe '.available_verifiables' do
      before do
        stub_primary_site
        allow(Gitlab::Geo::Replicator).to receive_messages(verification_enabled?: true, replication_enabled?: true)

        subject.save!
      end

      it 'returns records that have verification state records' do
        expect(subject.class.available_verifiables).to include(subject)
      end

      it 'joins the state table' do
        expect(subject.class.available_verifiables.to_sql)
          .to include('JOIN "_test_dummy_verifiable_model_states"')
      end

      it 'is chainable with other scopes' do
        expect { subject.class.available_verifiables.where(id: 1) }
          .not_to raise_error
      end

      context 'when the record has no state row' do
        before do
          DummyVerifiableModelState.delete_all
        end

        it 'excludes the record' do
          expect(subject.class.where(id: subject.id)).to exist
          expect(subject.class.available_verifiables).to be_empty
        end
      end
    end

    describe '.with_verification_state' do
      before do
        stub_primary_site
        allow(Gitlab::Geo::Replicator).to receive_messages(verification_enabled?: true, replication_enabled?: true)

        subject.save!
      end

      it 'returns records whose state row has the given state' do
        subject.verification_started!
        subject.verification_failed_with_message!('Test')

        expect(subject.class.with_verification_state(:verification_failed)).to contain_exactly(subject)
        expect(subject.class.with_verification_state(:verification_succeeded)).to be_empty
      end

      it 'filters on the state table' do
        expect(subject.class.with_verification_state(:verification_pending).to_sql)
          .to include(
            'JOIN "_test_dummy_verifiable_model_states"',
            '"_test_dummy_verifiable_model_states"."verification_state" = 0'
          )
      end

      it 'raises for an unknown state' do
        expect { subject.class.with_verification_state(:verification_bogus) }.to raise_error(KeyError)
      end
    end

    describe '.pluck_verification_details_in_range' do
      before do
        stub_primary_site
        allow(Gitlab::Geo::Replicator).to receive_messages(verification_enabled?: true, replication_enabled?: true)

        subject.save!
      end

      it 'returns the id and verification state of each state row in the range' do
        disabled_record = DummyVerifiableModel.create!
        disabled_record.verification_disabled!
        outside_record = DummyVerifiableModel.create!
        outside_record.verification_disabled!

        expect(DummyVerifiableModel.pluck_verification_details_in_range(subject.id..disabled_record.id))
          .to contain_exactly(
            [subject.id, DummyVerifiableModel.verification_state_value(:verification_pending)],
            [disabled_record.id, DummyVerifiableModel.verification_state_value(:verification_disabled)]
          )
      end

      it 'returns an empty array when the range has no state rows' do
        expect(DummyVerifiableModel.pluck_verification_details_in_range(non_existing_record_id..non_existing_record_id))
          .to eq([])
      end
    end

    describe '.mark_disabled_as_verification_pending' do
      before do
        stub_primary_site
        allow(Gitlab::Geo::Replicator).to receive_messages(verification_enabled?: true, replication_enabled?: true)

        subject.save!
      end

      it 'moves only the verification_disabled rows among the given ids to verification_pending', :aggregate_failures do
        disabled_record = DummyVerifiableModel.create!
        disabled_record.verification_disabled_with_message!('excluded from verification')

        subject.verification_started!
        subject.verification_failed_with_message!('foo')

        DummyVerifiableModel.mark_disabled_as_verification_pending([subject.id, disabled_record.id])

        expect(disabled_record.reload).to have_attributes(verification_pending?: true, verification_failure: nil)
        expect(subject.reload).to have_attributes(verification_failed?: true, verification_failure: 'foo')
      end

      it 'returns the number of updated rows' do
        disabled_record = DummyVerifiableModel.create!
        disabled_record.verification_disabled!

        expect(DummyVerifiableModel.mark_disabled_as_verification_pending([subject.id, disabled_record.id])).to eq(1)
      end

      it 'leaves disabled rows outside the given ids alone' do
        disabled_record = DummyVerifiableModel.create!
        disabled_record.verification_disabled!
        other_disabled_record = DummyVerifiableModel.create!
        other_disabled_record.verification_disabled!

        DummyVerifiableModel.mark_disabled_as_verification_pending([disabled_record.id])

        expect(other_disabled_record.reload.verification_disabled?).to be(true)
      end

      it 'returns 0 and does not log when none of the given ids is disabled', :aggregate_failures do
        subject.verification_started!
        subject.verification_failed_with_message!('foo')

        expect(Gitlab::Geo::Logger).not_to receive(:debug)
          .with(hash_including(message: 'Batch verification state transition'))

        expect(DummyVerifiableModel.mark_disabled_as_verification_pending([subject.id])).to eq(0)
        expect(subject.reload.verification_failed?).to be(true)
      end
    end
  end

  context 'when using the with_state_details scope' do
    where(model_classes: Gitlab::Geo::ModelMapper.available_models)
    with_them do
      let(:factory) { factory_name(model_classes) }

      it 'prevents n+1 queries' do
        create_list(factory, 4)

        expect { model_classes.with_state_details.all.map(&:verification_state) }
          .not_to exceed_query_limit(2)
      end
    end
  end
end
