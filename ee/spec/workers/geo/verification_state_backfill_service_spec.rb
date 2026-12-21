# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Geo::VerificationStateBackfillService, :geo, feature_category: :geo_replication do
  include EE::GeoHelpers

  shared_examples_for 'verification state separate table backfill' do |model|
    let_it_be(:primary_node, freeze: false) { create(:geo_node, :primary) }

    # Created once per model on a stubbed primary, so that each record gets its
    # state row.
    let_it_be(:verifiables) do
      RSpec::Mocks.with_temporary_scope do
        stub_primary_node
        stub_current_geo_node(primary_node)
        stub_container_registry_config(enabled: true)

        create_list(factory_name(model), 3)
      end
    end

    let(:verification_state_class) { model.verification_state_table_class }
    let(:verification_state_model_key) { model.verification_state_model_key }

    subject(:job) { described_class.new(model, batch_size: 1000) }

    before do
      stub_primary_node
      # Models whose verifiables scope applies selective sync (e.g. Project)
      # need an actual current node, not just a stubbed primary? predicate.
      stub_current_geo_node(primary_node)
      stub_container_registry_config(enabled: true)
    end

    describe '#execute' do
      context 'when verifiables are missing verification state records' do
        before do
          verification_state_class.where(verification_state_model_key => verifiables).delete_all
        end

        it 'creates verification state records' do
          expect { job.execute }.to change { verification_state_class.count }.from(0).to(3)
        end

        it 'avoids N+1 queries' do
          # create 3 records
          action = ActiveRecord::QueryRecorder.new { job.execute }

          verification_state_class.first.destroy!

          # create 1 record
          control = ActiveRecord::QueryRecorder.new { job.execute }

          expect(action.count).to eq(control.count)
        end
      end

      context 'when some resources become not-verifiable' do
        before do
          all_except_one = verifiables.map(&:id).last(2)
          stubbed_relation = model.primary_key_in(all_except_one)
          allow(model).to receive(:verifiables).and_return(stubbed_relation)
        end

        it 'deletes the verification state record' do
          expect { job.execute }.to change { verification_state_class.count }.from(3).to(2)
        end
      end

      context 'when no state row needs a change' do
        it 'returns false' do
          verifiables

          expect(job.execute).to be(false)
        end
      end

      context 'when a verifiable record was moved to verification_disabled' do
        let(:disabled_value) { Geo::VerificationState::VERIFICATION_STATE_VALUES[:verification_disabled] }
        let(:pending_value) { Geo::VerificationState::VERIFICATION_STATE_VALUES[:verification_pending] }
        let(:failed_value) { Geo::VerificationState::VERIFICATION_STATE_VALUES[:verification_failed] }
        let(:excluded_message) { 'File is not checksummable - Model 1 is excluded from verification' }
        let(:disabled_state_row) do
          verification_state_class.find_by(verification_state_model_key => verifiables.first.id)
        end

        before do
          verification_state_class
            .where(verification_state_model_key => verifiables.first.id)
            .update_all(verification_state: disabled_value, verification_failure: excluded_message)
        end

        it 'moves the record back to verification_pending and clears the failure message' do
          job.execute

          expect(disabled_state_row.reload).to have_attributes(
            verification_state: pending_value,
            verification_failure: nil
          )
        end

        it 'returns true when the resume is the only change' do
          expect(job.execute).to be(true)
        end

        it 'does not change rows in other verification states' do
          other_rows = verification_state_class.where.not(verification_state_model_key => verifiables.first.id)
          other_rows.update_all(verification_state: failed_value, verification_failure: 'foo')

          job.execute

          expect(other_rows.pluck(:verification_state)).to all(eq(failed_value))
        end

        context 'when the record is also not verifiable' do
          before do
            all_except_one = verifiables.map(&:id).last(2)
            stubbed_relation = model.primary_key_in(all_except_one)
            allow(model).to receive(:verifiables).and_return(stubbed_relation)
          end

          it 'deletes the state row instead of moving it back to pending' do
            job.execute

            expect(disabled_state_row).to be_nil
          end
        end

        context 'when more records are disabled than fit in one resume batch' do
          before do
            stub_const("#{described_class}::RESUME_BATCH_SIZE", 2)

            verification_state_class
              .where(verification_state_model_key => verifiables)
              .update_all(verification_state: disabled_value, verification_failure: excluded_message)
          end

          it 'moves the records back to verification_pending in slices', :aggregate_failures do
            resumed_slices = []
            allow(model).to receive(:mark_disabled_as_verification_pending).and_wrap_original do |method, ids|
              resumed_slices << ids
              method.call(ids)
            end

            job.execute

            expect(resumed_slices.map(&:size)).to match_array([2, 1])
            expect(resumed_slices.flatten).to match_array(verifiables.map(&:id))
            resumed_rows = verification_state_class.where(verification_state_model_key => verifiables)
            expect(resumed_rows.pluck(:verification_state)).to all(eq(pending_value))
          end
        end
      end
    end
  end

  # Built at file load time, before any stub exists, so it must not depend on a
  # current Geo node: verification_enabled_replicator_classes returns [] here.
  models = Gitlab::Geo::REPLICATOR_CLASSES.map(&:model).uniq

  models.each do |model|
    context "for #{model}" do
      it_behaves_like 'verification state separate table backfill', model
    end
  end

  # The batch insert is all-or-nothing, so a single group-owned upload used to
  # abort verification state creation for its whole batch range.
  context 'for Geo::BulkImportExportUploadUpload owned by a group' do
    let(:model) { Geo::BulkImportExportUploadUpload }
    let(:verification_state_class) { model.verification_state_table_class }
    let_it_be(:group) { create(:group) }

    let_it_be(:primary) { create(:geo_node, :primary) }

    let!(:group_owned) { create(:geo_bulk_import_export_upload_upload, group: group) }
    let!(:project_owned) { create(:geo_bulk_import_export_upload_upload) }

    before do
      stub_primary_node
      stub_current_geo_node(primary)
      verification_state_class.delete_all
    end

    it 'creates verification state records for group-owned and project-owned uploads' do
      expect { described_class.new(model, batch_size: 1000).execute }
        .to change { verification_state_class.count }.from(0).to(2)

      state = verification_state_class.find_by(bulk_import_export_upload_upload_id: group_owned.id)

      expect(state.namespace_id).to eq(group.id)
      expect(state.project_id).to be_nil
    end
  end
end
