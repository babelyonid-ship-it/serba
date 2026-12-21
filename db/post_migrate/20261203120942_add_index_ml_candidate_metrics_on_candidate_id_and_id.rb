# frozen_string_literal: true

class AddIndexMlCandidateMetricsOnCandidateIdAndId < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!

  milestone '19.7'

  TABLE_NAME = :ml_candidate_metrics
  INDEX_NAME = 'index_ml_candidate_metrics_on_candidate_id_and_id'

  def up
    add_concurrent_index TABLE_NAME, %i[candidate_id id], name: INDEX_NAME
  end

  def down
    remove_concurrent_index_by_name TABLE_NAME, INDEX_NAME
  end
end
