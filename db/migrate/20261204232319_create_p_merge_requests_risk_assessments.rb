# frozen_string_literal: true

class CreatePMergeRequestsRiskAssessments < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  def up
    create_table :p_merge_requests_risk_assessments,
      primary_key: [:id, :partition_month], options: 'PARTITION BY RANGE (partition_month)' do |t|
      t.bigserial :id, null: false
      t.bigint :merge_request_id, null: false
      t.bigint :project_id, null: false
      t.bigint :duo_workflow_id
      t.timestamps_with_timezone null: false
      t.datetime_with_timezone :completed_at
      t.date :partition_month, null: false
      t.integer :changed_files_count
      t.integer :assessed_files_count
      t.integer :status, limit: 2, null: false, default: 0
      t.integer :risk_level, limit: 2
      t.integer :schema_version, limit: 2, null: false
      t.binary :head_sha, null: false
      t.binary :patch_id_sha
      t.binary :criteria_digest, null: false
      t.binary :criteria, null: false
      t.binary :results

      t.check_constraint 'EXTRACT(day FROM partition_month) = 1',
        name: 'check_p_mr_risk_assessments_partition_month_first_day'
      t.check_constraint 'octet_length(head_sha) <= 32', name: 'check_p_mr_risk_assessments_head_sha_size'
      t.check_constraint 'octet_length(patch_id_sha) <= 32', name: 'check_p_mr_risk_assessments_patch_id_sha_size'
      t.check_constraint 'octet_length(criteria_digest) <= 32',
        name: 'check_p_mr_risk_assessments_criteria_digest_size'
      t.check_constraint 'octet_length(criteria) <= 65536', name: 'check_p_mr_risk_assessments_criteria_size'
      t.check_constraint 'octet_length(results) <= 65536', name: 'check_p_mr_risk_assessments_results_size'

      t.index [:merge_request_id, :patch_id_sha, :criteria_digest, :partition_month], unique: true,
        name: 'idx_p_mr_risk_assessments_on_mr_patch_id_criteria_and_month'
      t.index :project_id, name: 'index_p_mr_risk_assessments_on_project_id'
      t.index :duo_workflow_id, name: 'index_p_mr_risk_assessments_on_duo_workflow_id'
    end
  end

  def down
    drop_table :p_merge_requests_risk_assessments
  end
end
