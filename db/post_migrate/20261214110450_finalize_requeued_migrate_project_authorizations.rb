# frozen_string_literal: true

class FinalizeRequeuedMigrateProjectAuthorizations < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  disable_ddl_transaction!

  restrict_gitlab_migration gitlab_schema: :gitlab_main

  def up
    ensure_batched_background_migration_is_finished(
      job_class_name: 'MigrateProjectAuthorizations',
      table_name: :project_authorizations,
      column_name: :user_id,
      job_arguments: [],
      finalize: true
    )
  end

  def down; end
end
