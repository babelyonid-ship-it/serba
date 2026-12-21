# frozen_string_literal: true

module Ai
  module DuoWorkflows
    class WorkflowWorkItem < ::ApplicationRecord
      include WorkflowLinkable

      self.table_name = :duo_workflows_workflow_work_items

      links_workflow_to :work_item, class_name: 'WorkItem', inverse_of: false

      scope :created_for_work_items_order_by_id_asc, ->(ids) {
        link_type_created.where(work_item_id: ids).order(:id)
      }

      # The first `created` link per work item; a work item has at most one attributed session.
      scope :first_created_for_work_items, ->(ids) {
        created_for_work_items_order_by_id_asc(ids)
          .reorder(:work_item_id, :id)
          .select('DISTINCT ON (work_item_id) work_item_id, workflow_id')
      }

      # @note Returns one `Workflow` row per work item, with the work item's id as `presence_work_item_id`.
      def self.workflows_for_first_created_links(ids)
        workflows = Workflow.arel_table
        first_links = first_created_for_work_items(ids).arel.as('first_links')

        Workflow
          .joins(workflows.join(first_links).on(first_links[:workflow_id].eq(workflows[:id])).join_sources)
          .select(workflows[Arel.star], first_links[:work_item_id].as('presence_work_item_id'))
      end

      enum :link_type, {
        # the work item the flow was initiated against, e.g. a developer flow
        # started from the work item via the "Implement with GitLab Duo" button.
        source: 0,
        # the work item was created by the flow, e.g. the agent created a new
        # work item via the API (`glab`) while the workflow was running.
        created: 1
      }, prefix: true
    end
  end
end
