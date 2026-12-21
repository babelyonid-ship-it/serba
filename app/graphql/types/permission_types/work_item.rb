# frozen_string_literal: true

module Types
  module PermissionTypes
    class WorkItem < BasePermissionType
      graphql_name 'WorkItemPermissions'
      description 'Check permissions for the current user on a work item'

      authorize_granular_token parent_authorizes: :read_work_item

      abilities :read_work_item, :update_work_item, :delete_work_item,
        :admin_work_item, :set_work_item_metadata,
        :create_note, :admin_work_item_link, :mark_note_as_internal,
        :report_spam, :move_work_item, :clone_work_item, :summarize_comments,
        :update_work_item_hierarchy

      ability_field :admin_parent_link,
        deprecated: {
          reason: :renamed,
          replacement: 'WorkItemPermissions.updateWorkItemHierarchy',
          milestone: '19.7'
        }

      def admin_parent_link
        update_work_item_hierarchy
      end
    end
  end
end

::Types::PermissionTypes::WorkItem.prepend_mod
