# frozen_string_literal: true

class PrepareRemovalPackagesPackageFilesVerificationIndexes < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  STATE_INDEX = 'index_packages_package_files_on_verification_state'
  NEEDS_INDEX = 'packages_packages_needs_verification'
  PENDING_INDEX = 'packages_packages_pending_verification'
  FAILED_INDEX = 'packages_packages_failed_verification'

  def up
    # Follow-up issue to remove the indexes https://gitlab.com/gitlab-org/gitlab/-/work_items/645959
    prepare_async_index_removal :packages_package_files, :verification_state, name: STATE_INDEX

    prepare_async_index_removal :packages_package_files, :verification_state, name: NEEDS_INDEX

    prepare_async_index_removal :packages_package_files, :verified_at, name: PENDING_INDEX

    prepare_async_index_removal :packages_package_files, :verification_retry_at, name: FAILED_INDEX
  end

  def down
    # Tested by running db:migrate:down and db:migrate:up locally on the main, ci and sec databases.
    # Only removes the queued removals: indexes the async job has already dropped are not recreated.
    unprepare_async_index_by_name :packages_package_files, STATE_INDEX
    unprepare_async_index_by_name :packages_package_files, NEEDS_INDEX
    unprepare_async_index_by_name :packages_package_files, PENDING_INDEX
    unprepare_async_index_by_name :packages_package_files, FAILED_INDEX
  end
end
