# frozen_string_literal: true

class AddFailureReasonToPMergeRequestsRiskAssessments < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    add_column :p_merge_requests_risk_assessments, :failure_reason, :smallint
  end
end
