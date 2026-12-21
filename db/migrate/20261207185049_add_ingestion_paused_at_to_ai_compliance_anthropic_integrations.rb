# frozen_string_literal: true

class AddIngestionPausedAtToAiComplianceAnthropicIntegrations < Gitlab::Database::Migration[2.4]
  milestone '19.7'

  def change
    add_column :ai_compliance_anthropic_integrations, :ingestion_paused_at, :datetime_with_timezone
  end
end
