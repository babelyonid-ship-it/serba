# frozen_string_literal: true

module Types
  module Ai
    module Catalog
      # rubocop: disable Graphql/AuthorizeTypes -- The parent version, or the project field resolver, authorizes
      class SoftwareFactoryStageType < ::Types::BaseObject
        graphql_name 'AiCatalogSoftwareFactoryStage'
        description 'A stage of an AI catalog Software Factory configuration.'
        authorize_granular_token parent_authorizes: :read_ai_catalog_item

        AI_WORKFLOW_SCOPES = [:api, :read_api, :ai_workflows].freeze
        private_constant :AI_WORKFLOW_SCOPES

        def self.authorization_scopes
          super + [:ai_workflows]
        end

        field :catalog_flow_id, ::Types::GlobalIDType[::Ai::Catalog::Item],
          null: true,
          description: 'Global ID of the AI catalog flow the stage runs. ' \
            'Null when the stage runs a foundational flow, or the default flow of the Software Factory definition.'

        field :checkpoint, GraphQL::Types::Boolean,
          null: false,
          scopes: AI_WORKFLOW_SCOPES,
          description: 'Indicates the stage waits for approval before the next stage starts.'

        field :enabled, GraphQL::Types::Boolean,
          null: false,
          scopes: AI_WORKFLOW_SCOPES,
          description: 'Indicates the stage is enabled.'

        field :foundational_flow_reference, GraphQL::Types::String,
          null: true,
          description: 'Reference of the foundational flow the stage runs, for example `developer/v1`. ' \
            'Null when the stage runs an AI catalog flow, or the default flow of the Software Factory definition.'

        field :key, GraphQL::Types::String,
          null: false,
          scopes: AI_WORKFLOW_SCOPES,
          description: 'Key of the stage.'

        field :manual, GraphQL::Types::Boolean,
          null: false,
          scopes: AI_WORKFLOW_SCOPES,
          description: 'Indicates the stage is done by hand, without a flow.'

        field :mark_merge_requests_ready, GraphQL::Types::Boolean,
          null: false,
          scopes: AI_WORKFLOW_SCOPES,
          description: 'Indicates the stage marks its merge requests as ready.'

        field :metadata, GraphQL::Types::JSON, # rubocop:disable Graphql/JSONType -- each flow defines its own keys
          null: true,
          feature_category: :dap_triggers,
          scopes: AI_WORKFLOW_SCOPES,
          description: 'Settings of the stage for its flow. GitLab passes them through and does not read them.'

        field :status, GraphQL::Types::String,
          null: true,
          scopes: AI_WORKFLOW_SCOPES,
          description: 'Work item status that starts the stage.'

        def catalog_flow_id
          return unless object.flow.is_a?(Integer)

          ::Gitlab::GlobalId.build(model_name: ::Ai::Catalog::Item.name, id: object.flow)
        end

        def foundational_flow_reference
          object.flow if object.flow.is_a?(String)
        end
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
