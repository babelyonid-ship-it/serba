# frozen_string_literal: true

class AddAiProjectMemoriesPerUserToPlanLimits < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    add_column :plan_limits, :ai_project_memories_per_user, :integer, default: 50, null: false
  end
end
