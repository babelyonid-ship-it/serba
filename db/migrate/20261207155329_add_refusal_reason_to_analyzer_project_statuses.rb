# frozen_string_literal: true

class AddRefusalReasonToAnalyzerProjectStatuses < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    add_column :analyzer_project_statuses, :refusal_reason, :smallint
  end
end
