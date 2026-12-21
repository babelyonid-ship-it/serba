# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequests::DeleteExternalDiffFilesWorker, feature_category: :code_review_workflow do
  let_it_be(:merge_request) { create(:merge_request, :skip_diff_creation) }
  let_it_be(:other_merge_request) { create(:merge_request, :skip_diff_creation) }

  let!(:regular_diff) { create(:merge_request_diff, :external, merge_request: merge_request) }
  let!(:merge_head_diff) { create(:merge_request_diff, :external, :merge_head, merge_request: merge_request) }
  let!(:other_diff) { create(:merge_request_diff, :external, merge_request: other_merge_request) }

  let(:rows) { MergeRequestDiff.pluck_external_diff_attributes([merge_request.id]) }

  describe '.enqueue' do
    it 'enqueues the rows in batches' do
      stub_const("#{described_class}::BATCH_SIZE", 1)

      expect(described_class).to receive(:bulk_perform_async).with(rows.map { |row| [[row]] })

      described_class.enqueue(rows)
    end

    it 'enqueues nothing without rows' do
      expect(described_class).not_to receive(:bulk_perform_async)

      described_class.enqueue([])
    end
  end

  describe '#perform' do
    subject(:perform) { described_class.new.perform(rows) }

    it_behaves_like 'an idempotent worker' do
      let(:job_args) { [rows] }
    end

    context 'when the diff rows are already deleted' do
      before do
        rows
        MergeRequestDiff.where(merge_request_id: merge_request.id).delete_all
      end

      it 'removes the files of the diffs and keeps the files of other diffs', :aggregate_failures do
        expect(regular_diff.external_diff.file).to be_exists

        perform

        expect(regular_diff.external_diff.file).not_to be_exists
        expect(merge_head_diff.external_diff.file).not_to be_exists
        expect(other_diff.external_diff.file).to be_exists
      end
    end

    context 'with object storage and a bucket prefix' do
      let(:object_path) { regular_diff.external_diff.file.path }

      def object_exists?(path)
        options = ExternalDiffUploader.object_store_options

        Fog::Storage.new(ExternalDiffUploader.object_store_credentials)
          .directories.new(key: options.remote_directory)
          .files.head(path).present?
      end

      before do
        stub_external_diffs_setting(enabled: true)
        stub_external_diffs_object_storage(ExternalDiffUploader)
        allow(ExternalDiffUploader.object_store_options).to receive(:bucket_prefix).and_return('my/prefix')

        regular_diff.external_diff.migrate!(ObjectStorage::Store::REMOTE)
        regular_diff.reload

        rows
        MergeRequestDiff.where(merge_request_id: merge_request.id).delete_all
      end

      it 'removes the object', :aggregate_failures do
        expect(object_path).to start_with('my/prefix/')
        expect(object_exists?(object_path)).to be(true)

        perform

        expect(object_exists?(object_path)).to be(false)
      end
    end

    context 'when Google Cloud Storage reports an object as missing' do
      before do
        allow_next_instances_of(ExternalDiffUploader, 2) do |uploader|
          allow(uploader).to receive(:remove!).and_wrap_original do |original|
            raise ::Google::Apis::ClientError, 'notFound' if uploader.model.id == regular_diff.id

            original.call
          end
        end
      end

      it 'logs the error and removes the other files', :aggregate_failures do
        expect(Gitlab::ErrorTracking).to receive(:log_exception)
          .with(an_instance_of(::Google::Apis::ClientError), merge_request_diff_id: regular_diff.id)

        perform

        expect(merge_head_diff.external_diff.file).not_to be_exists
      end
    end
  end
end
