# frozen_string_literal: true

module EE
  module WorkItems
    module DataSync
      module BaseService
        extend ::Gitlab::Utils::Override

        override :skip_target_work_item_type_resolution_for_epic?
        def skip_target_work_item_type_resolution_for_epic?
          work_item.work_item_type&.epic?
        end

        # @note The copy is created before its parent link, so a link the target cannot hold
        #   would fail a move after the source is already closed.
        override :verify_target_work_item_type
        def verify_target_work_item_type
          response = super
          return response if response.error? || skip_target_work_item_type_resolution?
          return response unless work_item.parent_link.present?
          return response unless resolved_target_work_item_type.legacy_test_case?(target_namespace)

          error(
            s_('DataSync|Unable to perform this action. The target namespace does not support test cases ' \
              'with a parent item. Remove the parent and try again.'),
            :unprocessable_entity
          )
        end
      end
    end
  end
end
