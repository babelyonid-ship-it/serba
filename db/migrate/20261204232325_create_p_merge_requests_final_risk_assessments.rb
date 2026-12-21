# frozen_string_literal: true

class CreatePMergeRequestsFinalRiskAssessments < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  def up
    create_table :p_merge_requests_final_risk_assessments,
      primary_key: [:merge_request_id, :merged_at], options: 'PARTITION BY RANGE (merged_at)' do |t|
      t.bigint :merge_request_id, null: false
      t.bigint :project_id, null: false
      t.bigint :duo_workflow_id
      t.datetime_with_timezone :merged_at, null: false
      t.datetime_with_timezone :assessed_at, null: false
      t.datetime_with_timezone :created_at, null: false
      t.integer :changed_files_count, null: false
      t.integer :assessed_files_count, null: false
      t.integer :risk_level, limit: 2
      t.integer :schema_version, limit: 2, null: false
      t.binary :head_sha, null: false
      t.binary :patch_id_sha, null: false
      t.binary :criteria_digest, null: false
      t.binary :criteria, null: false
      t.binary :results, null: false

      t.check_constraint 'octet_length(head_sha) <= 32', name: 'check_p_mr_final_risk_assessments_head_sha_size'
      t.check_constraint 'octet_length(patch_id_sha) <= 32',
        name: 'check_p_mr_final_risk_assessments_patch_id_sha_size'
      t.check_constraint 'octet_length(criteria_digest) <= 32',
        name: 'check_p_mr_final_risk_assessments_criteria_digest_size'
      t.check_constraint 'octet_length(criteria) <= 65536',
        name: 'check_p_mr_final_risk_assessments_criteria_size'
      t.check_constraint 'octet_length(results) <= 65536', name: 'check_p_mr_final_risk_assessments_results_size'

      t.index :project_id, name: 'index_p_mr_final_risk_assessments_on_project_id'
      t.index :duo_workflow_id, name: 'index_p_mr_final_risk_assessments_on_duo_workflow_id'
    end
  end

  def down
    drop_table :p_merge_requests_final_risk_assessments
  end
end
