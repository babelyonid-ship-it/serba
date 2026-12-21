# frozen_string_literal: true

class AddSessionReferenceConstraintToProjectComplianceViolations < Gitlab::Database::Migration[2.4]
  milestone '19.7'
  disable_ddl_transaction!

  TABLE_NAME = :project_compliance_violations
  CONSTRAINT_NAME = 'check_project_compliance_violations_ai_event_has_one_session'

  # @note `audit_event_cloud_id` is set only for AI audit events, which
  #   `check_project_compliance_violations_ai_event_has_cloud_id` enforces. The table is small, so the
  #   constraint is validated here. `ai_governance_session_id` is new and empty, and every AI violation
  #   was written while `workflow_id` was required, so existing rows satisfy it.
  def up
    add_check_constraint(
      TABLE_NAME,
      'audit_event_cloud_id IS NULL OR num_nonnulls(workflow_id, ai_governance_session_id) = 1',
      CONSTRAINT_NAME
    )
  end

  def down
    remove_check_constraint TABLE_NAME, CONSTRAINT_NAME
  end
end
