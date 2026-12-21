# frozen_string_literal: true

module Types
  module Ai
    module Catalog
      class ItemConsumerSoftwareFactoryType < ::Types::BaseObject
        graphql_name 'AiCatalogItemConsumerSoftwareFactory'
        feature_category :dap_triggers
        authorize :read_ai_catalog_software_factory
        authorize_granular_token permissions: :read_ai_catalog_software_factory,
          boundary: :project, boundary_type: :project
        description 'State of a Software Factory configured in a project.'

        field :newer_version_available, GraphQL::Types::Boolean,
          null: false,
          description: 'Indicates the Software Factory has a released version newer than the version ' \
            'the project is pinned to. Always `false` when the project tracks the latest version.'

        field :definition_update_available, GraphQL::Types::Boolean,
          null: false,
          description: 'Indicates the triggers of the Software Factory were built from a factory definition ' \
            'version older than the current one. Always `false` when the Software Factory has no triggers.'

        field :must_update, GraphQL::Types::Boolean,
          null: false,
          description: 'Indicates the triggers of the Software Factory were built from a factory definition ' \
            'version below the minimum version of the current definition, so they are off until the project ' \
            'updates the Software Factory. Always `false` when the Software Factory has no triggers.'

        field :last_triggers_build, ::Types::Ai::DapFactory::TriggersBuildType,
          null: true,
          feature_category: :dap_triggers,
          experiment: { milestone: '19.8' },
          description: 'Outcome of the last run that built the triggers of the Software Factory. `null` when the ' \
            'Software Factory is disabled or no recent outcome is kept.'

        def definition_update_available
          with_definition_state(&:update_available?)
        end

        def must_update
          with_definition_state(&:must_update?)
        end

        def newer_version_available
          return false if object.pinned_version_prefix.nil?

          ::Gitlab::Graphql::Lazy.with_value(item) do |resolved_item|
            latest_version = resolved_item.latest_released_version_with_fallback

            latest_version.present? && latest_version.version != object.pinned_version_prefix
          end
        end

        def last_triggers_build
          return unless object.enabled?

          ::Ai::DapFactory::ReconcileResult.for(object)
        end

        private

        def item
          ::Gitlab::Graphql::Loaders::BatchModelLoader.new(
            ::Ai::Catalog::Item, object.ai_catalog_item_id, [:latest_version, :latest_released_version]
          ).find
        end

        # @note Not `DefinitionState.for`, which runs one query for each consumer.
        def recorded_definition_version
          BatchLoader::GraphQL.for(object.id).batch do |consumer_ids, loader|
            ::Ai::FlowTrigger.oldest_factory_definition_versions(consumer_ids).each do |id, version|
              loader.call(id, version)
            end
          end
        end

        def with_definition_state
          ::Gitlab::Graphql::Lazy.with_value(recorded_definition_version) do |version|
            yield definition_state(version)
          end
        end

        def definition_state(recorded_version)
          ::Ai::DapFactory::DefinitionState.new(recorded_version: recorded_version,
            definition: ::Gitlab::Ai::DapFactory::Definition.current)
        end
      end
    end
  end
end
