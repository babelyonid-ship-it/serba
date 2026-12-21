# frozen_string_literal: true

class CreateDependencyManagementRemediationDismissals < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    create_table :dependency_management_remediation_dismissals do |t|
      t.timestamps_with_timezone null: false
      t.datetime_with_timezone :dismissed_at, null: false
      t.bigint :project_id, null: false
      t.references :remediation, null: false, index: false,
        foreign_key: { to_table: :dependency_management_remediations, on_delete: :cascade }
      # Loose FK, nullified so a close survives its merge request being deleted.
      t.bigint :merge_request_id
      t.text :version, limit: 255, null: false

      t.index [:remediation_id, :version], unique: true,
        name: 'idx_dm_remediation_dismissals_on_remediation_and_version'
      t.index :project_id, name: 'idx_dm_remediation_dismissals_on_project_id'
      t.index :merge_request_id, name: 'idx_dm_remediation_dismissals_on_merge_request_id'
    end
  end
end
