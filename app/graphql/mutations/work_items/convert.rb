# frozen_string_literal: true

module Mutations
  module WorkItems
    class Convert < BaseMutation
      graphql_name 'WorkItemConvert'
      description "Converts the work item to a new type"

      include Mutations::SpamProtection

      authorize :update_work_item
      authorize_granular_token permissions: :update_work_item,
        boundaries: [
          { boundary_argument: :id, boundary: :resource_parent, boundary_type: :project },
          { boundary_argument: :id, boundary: :resource_parent, boundary_type: :group }
        ]

      argument :id, ::Types::GlobalIDType[::WorkItem],
        required: true,
        description: 'Global ID of the work item.'
      argument :work_item_type_id, ::Types::GlobalIDType[::WorkItems::Type],
        required: true,
        description: 'Global ID of the new work item type.'

      field :work_item, ::Types::WorkItemType,
        null: true,
        description: 'Updated work item.'

      def resolve(attributes)
        work_item = authorized_find!(id: attributes[:id])

        work_item_type = find_work_item_type!(attributes[:work_item_type_id], work_item)

        result = ::WorkItems::ConvertService.new(
          work_item,
          current_user: current_user,
          work_item_type: work_item_type,
          perform_spam_check: true
        ).execute

        raise_resource_not_available_error!(result.message) if result.reason.in?(%i[not_convertible forbidden])

        check_spam_action_response!(work_item)

        {
          work_item: (result[:work_item] if result.success?),
          errors: Array.wrap(result.message)
        }
      end

      private

      def find_work_item_type!(gid, work_item)
        work_item_type = ::WorkItems::TypesFramework::Provider.new(work_item.namespace).find_by_gid(gid)

        return work_item_type if work_item_type.present?

        message = format(_('Work Item type %{gid} was not found'), gid: gid)
        raise_resource_not_available_error! message
      end
    end
  end
end
