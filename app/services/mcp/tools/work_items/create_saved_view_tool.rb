# frozen_string_literal: true

module Mcp
  module Tools
    module WorkItems
      class CreateSavedViewTool < BaseTool
        include SaveWorkItemSavedViewCommon

        register_version VERSIONS[:v0_1_0], {
          operation_name: 'workItemSavedViewCreate',
          graphql_operation: load_graphql('work_items/create_saved_view.mutation.graphql')
        }

        DEFAULT_SORT = 'CREATED_DESC'

        def build_variables
          ensure_single_parent_identifier!
          raise ArgumentError, 'name is required when creating a saved view' if params[:name].blank?

          input = {
            namespacePath: resolve_parent[:full_path],
            name: params[:name],
            description: params[:description],
            filters: filters_input || {},
            displaySettings: params[:display_settings] || {},
            sort: params[:sort] || DEFAULT_SORT,
            isPrivate: params.fetch(:is_private, true)
          }.compact

          { input: input }
        end
      end
    end
  end
end
