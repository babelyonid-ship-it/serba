# frozen_string_literal: true

class PrepareAsyncIndexOnInstallablePackageFilesPackageIdFileNameId < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.7'

  TABLE_NAME = :packages_package_files
  INDEX_NAME = :idx_pkgs_installable_package_files_on_package_id_file_name_id
  COLUMNS = %i[package_id file_name id]

  # @todo Create the index synchronously and remove the replaced index: https://gitlab.com/gitlab-org/gitlab/-/work_items/643467
  def up
    # rubocop:disable Migration/PreventIndexCreation -- https://gitlab.com/gitlab-org/database-team/team-tasks/-/work_items/698
    prepare_async_index TABLE_NAME, COLUMNS, name: INDEX_NAME, where: 'status = 0'
    # rubocop:enable Migration/PreventIndexCreation
  end

  def down
    unprepare_async_index TABLE_NAME, COLUMNS, name: INDEX_NAME
  end
end
