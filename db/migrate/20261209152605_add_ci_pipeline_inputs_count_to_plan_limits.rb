# frozen_string_literal: true

class AddCiPipelineInputsCountToPlanLimits < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  def change
    add_column :plan_limits, :ci_pipeline_inputs_count, :integer, default: 20, null: false
  end
end
