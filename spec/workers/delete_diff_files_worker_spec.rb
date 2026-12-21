# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DeleteDiffFilesWorker, feature_category: :code_review_workflow do
  describe '#perform' do
    let(:merge_request) { create(:merge_request) }
    let(:merge_request_diff) { merge_request.merge_request_diff }

    it 'deletes all merge request diff files' do
      expect { described_class.new.perform(merge_request_diff.id) }
        .to change { merge_request_diff.merge_request_diff_files.count }
        .from(20).to(0)
    end

    it 'updates state to without_files' do
      expect { described_class.new.perform(merge_request_diff.id) }
        .to change { merge_request_diff.reload.state }
        .from('collected').to('without_files')
    end

    it 'resets the files_count of the diff' do
      expect { described_class.new.perform(merge_request_diff.id) }
        .to change { merge_request_diff.reload.files_count }
        .from(20).to(0)
    end

    it 'does nothing if diff was already marked as "without_files"' do
      merge_request_diff.clean!

      expect_next_found_instance_of(MergeRequestDiff) do |diff|
        expect(diff).not_to receive(:clean_files!)
      end

      described_class.new.perform(merge_request_diff.id)
    end

    context 'when the diff is stored externally' do
      before do
        stub_external_diffs_setting(enabled: true)
      end

      it 'removes the external file and resets the storage columns', :aggregate_failures do
        file = merge_request_diff.external_diff

        expect(merge_request_diff).to be_stored_externally
        expect(file).to exist

        described_class.new.perform(merge_request_diff.id)
        merge_request_diff.reload

        expect(file).not_to exist
        expect(merge_request_diff).to be_without_files
        expect(merge_request_diff).not_to be_stored_externally
        expect(merge_request_diff.external_diff_store).to eq(ObjectStorage::Store::LOCAL)
        expect(merge_request_diff.external_diff).to be_blank
      end

      it 'cleans a diff that is "without_files" but still stored externally', :aggregate_failures do
        merge_request_diff.clean!
        file = merge_request_diff.external_diff

        expect(merge_request_diff).to be_stored_externally

        described_class.new.perform(merge_request_diff.id)
        merge_request_diff.reload

        expect(file).not_to exist
        expect(merge_request_diff).not_to be_stored_externally
        expect(merge_request_diff.external_diff).to be_blank
      end
    end

    it 'does nothing if the diff no longer exists' do
      expect(MergeRequestDiffFile).not_to receive(:where)

      expect { described_class.new.perform(non_existing_record_id) }.not_to raise_error
    end

    it 'rollsback if something goes wrong' do
      error = RuntimeError.new('something went wrong')

      expect(MergeRequestDiffFile).to receive_message_chain(:where, :delete_all)
        .and_raise(error)

      expect { described_class.new.perform(merge_request_diff.id) }
        .to raise_error(error)

      merge_request_diff.reload

      expect(merge_request_diff.state).to eq('collected')
      expect(merge_request_diff.merge_request_diff_files.count).to eq(20)
    end
  end
end
