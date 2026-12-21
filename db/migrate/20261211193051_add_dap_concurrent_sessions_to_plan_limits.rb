# frozen_string_literal: true

class AddDapConcurrentSessionsToPlanLimits < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    add_column :plan_limits, :dap_concurrent_sessions, :integer, default: 0, null: false
  end
end
