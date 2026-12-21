# frozen_string_literal: true

class PrepareRemovalIndexRoutesOnIdForTopLevelPaths < Gitlab::Database::Migration[2.4]
  milestone '19.8'

  INDEX_NAME = 'index_routes_on_id_for_top_level_paths'

  # @todo Index to be destroyed synchronously in https://gitlab.com/gitlab-org/gitlab/-/work_items/644133
  def up
    prepare_async_index_removal :routes, :id, name: INDEX_NAME
  end

  def down
    unprepare_async_index :routes, :id, name: INDEX_NAME
  end
end
