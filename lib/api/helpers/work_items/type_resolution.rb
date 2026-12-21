# frozen_string_literal: true

module API
  module Helpers
    module WorkItems
      module TypeResolution
        # @note IDs resolve like GraphQL workItemConvert, names like the /type quick action.
        def find_work_item_type!(namespace, name: nil, id: nil)
          provider = ::WorkItems::TypesFramework::Provider.new(namespace)
          work_item_type =
            if id
              provider.find_by_id(id)
            else
              provider.filtered_types.find { |type| type.name.casecmp?(name.to_s) }
            end

          work_item_type || not_found!('Work item type')
        end
      end
    end
  end
end
