# frozen_string_literal: true

module MergeRequests
  # Removes the external diff files of diff rows deleted in bulk, which skips the uploader.
  class DeleteExternalDiffFilesWorker # rubocop:disable Sidekiq/EnforceDatabaseHealthSignalDeferral -- removes files from storage and makes no database writes
    include ApplicationWorker

    data_consistency :delayed
    feature_category :code_review_workflow
    urgency :low
    idempotent!
    concurrency_limit -> { 100 }

    BATCH_SIZE = 100

    # @note Call after the rows are deleted, so a failed delete keeps the diffs readable.
    def self.enqueue(rows)
      return if rows.blank?

      bulk_perform_async(rows.each_slice(BATCH_SIZE).map { |batch| [batch] })
    end

    # @note `remove_external_diff!` finds no file on a record that was never read.
    #   Only Google Cloud Storage raises for a missing object, as in ObjectStorage::FogHelpers.
    def perform(rows)
      rows.each do |row|
        diff = MergeRequestDiff.from_external_diff_attributes(row)
        diff.external_diff.remove!
      rescue ::Google::Apis::ClientError => e
        Gitlab::ErrorTracking.log_exception(e, merge_request_diff_id: diff.id)
      end
    end
  end
end

MergeRequests::DeleteExternalDiffFilesWorker.prepend_mod
