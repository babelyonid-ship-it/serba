# frozen_string_literal: true

class AddIndexImportFailuresOnProjectIdForGithubSyncSkips < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  INDEX_NAME = 'index_import_failures_on_project_id_for_github_sync_skips'
  # The class name Import::Sync::Repositories::WorkItems::RejectedObjectSkipper stores as the source.
  SOURCE = 'Import::Sync::Repositories::WorkItems::RejectedObjectSkipper'

  def up
    add_concurrent_index :import_failures, :project_id, where: "source = '#{SOURCE}'", name: INDEX_NAME
  end

  def down
    remove_concurrent_index_by_name :import_failures, INDEX_NAME
  end
end
