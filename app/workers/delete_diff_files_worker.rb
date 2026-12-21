# frozen_string_literal: true

class DeleteDiffFilesWorker # rubocop:disable Scalability/IdempotentWorker
  include ApplicationWorker

  data_consistency :always

  sidekiq_options retry: 3

  feature_category :code_review_workflow

  def perform(merge_request_diff_id)
    merge_request_diff = MergeRequestDiff.find_by_id(merge_request_diff_id)

    return unless merge_request_diff
    return if merge_request_diff.without_files? && !merge_request_diff.stored_externally?

    merge_request_diff.clean_files!
  end
end
