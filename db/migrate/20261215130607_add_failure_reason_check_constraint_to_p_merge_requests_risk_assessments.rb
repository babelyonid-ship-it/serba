# frozen_string_literal: true

class AddFailureReasonCheckConstraintToPMergeRequestsRiskAssessments < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.8'

  TABLE_NAME = :p_merge_requests_risk_assessments
  CONSTRAINT_NAME = 'check_p_mr_risk_assessments_failure_reason_when_failed'
  FAILED_STATUS = 2

  def up
    add_check_constraint TABLE_NAME, "(status = #{FAILED_STATUS}) = (failure_reason IS NOT NULL)", CONSTRAINT_NAME
  end

  def down
    remove_check_constraint TABLE_NAME, CONSTRAINT_NAME
  end
end
