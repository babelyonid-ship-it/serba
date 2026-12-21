# frozen_string_literal: true

module Types
  module PermissionTypes
    module Ai
      module Catalog
        class ItemConsumer < BasePermissionType
          graphql_name 'AiCatalogItemConsumerPermissions'
          description 'Check permissions for the current user on an AI catalog item consumer.'

          # Not `parent_authorizes:`, which finds the boundary from the raw consumer: for a consumer
          # a project inherits, `ItemConsumerType` authorizes the project, and its `user_permissions`
          # returns that same subject, so this check uses the boundary the parent checked.
          authorize_granular_token permissions: :read_ai_catalog_item_consumer,
            boundaries: [
              { boundary: :project, boundary_type: :project },
              { boundary: :group, boundary_type: :group }
            ]

          abilities :read_ai_catalog_item_consumer, :admin_ai_catalog_item_consumer, :execute_ai_catalog_item

          ability_field :read_ai_catalog_item_consumer_variable,
            experiment: { milestone: '19.7' },
            description: 'If `true`, the user can read the flow variables of the item consumer.'

          ability_field :update_ai_catalog_item_consumer_variable,
            experiment: { milestone: '19.7' },
            description: 'If `true`, the user can update the flow variables of the item consumer.'
        end
      end
    end
  end
end
