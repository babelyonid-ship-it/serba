# frozen_string_literal: true

class DeleteAbuseEventsWithoutAbuseReport < Gitlab::Database::Migration[2.4]
  restrict_gitlab_migration gitlab_schema: :gitlab_main_org
  disable_ddl_transaction!
  milestone '19.7'

  BATCH_SIZE = 1000

  def up
    define_batchable_model(:abuse_events).each_batch(of: BATCH_SIZE) do |batch|
      batch.where(abuse_report_id: nil).delete_all
    end
  end

  def down
    # no-op: deleted rows cannot be restored
  end
end
