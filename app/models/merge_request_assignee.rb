# frozen_string_literal: true

class MergeRequestAssignee < ApplicationRecord
  belongs_to :merge_request, touch: true
  belongs_to :assignee, class_name: "User", foreign_key: :user_id, inverse_of: :merge_request_assignees
  belongs_to :project

  validates :assignee, uniqueness: { scope: :merge_request_id }

  scope :in_projects, ->(project_ids) { where(project_id: project_ids) }
  scope :for_assignee, ->(user) { where(assignee: user) }
  # Only the columns in index_merge_request_assignees_on_user_id_project_id_and_mr_id,
  # so the batch load stays on that index.
  scope :with_issuables_for_update, -> do
    select(:user_id, :merge_request_id, :project_id).preload(merge_request: {
      target_project: [
        :project_namespace, :project_feature, { namespace: :namespace_settings_with_ancestors_inherited_settings }
      ]
    })
  end

  def cache_key
    [model_name.cache_key, id, assignee.cache_key]
  end
end
