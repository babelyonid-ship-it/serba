# frozen_string_literal: true

class AddGitEgressLimitToPlanLimits < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  def change
    add_column :plan_limits, :git_egress_bytes_per_month, :bigint, default: 0, null: false
    add_column :plan_limits, :git_egress_limit_mode, :smallint, default: 0, null: false
  end
end
