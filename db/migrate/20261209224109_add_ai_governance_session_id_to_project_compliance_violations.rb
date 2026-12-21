# frozen_string_literal: true

class AddAiGovernanceSessionIdToProjectComplianceViolations < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  def change
    add_column :project_compliance_violations, :ai_governance_session_id, :bigint, if_not_exists: true
  end
end
