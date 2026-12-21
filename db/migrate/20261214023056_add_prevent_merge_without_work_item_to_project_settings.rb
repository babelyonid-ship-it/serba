# frozen_string_literal: true

class AddPreventMergeWithoutWorkItemToProjectSettings < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  def change
    add_column :project_settings, :prevent_merge_without_work_item, :boolean, default: false, null: false
  end
end
