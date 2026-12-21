# frozen_string_literal: true

class AddNotNullConstraintToAbuseEventsAbuseReportId < Gitlab::Database::Migration[2.4]
  disable_ddl_transaction!
  milestone '19.7'

  def up
    add_not_null_constraint :abuse_events, :abuse_report_id
  end

  def down
    remove_not_null_constraint :abuse_events, :abuse_report_id
  end
end
