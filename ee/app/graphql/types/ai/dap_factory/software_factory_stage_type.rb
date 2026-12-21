# frozen_string_literal: true

module Types
  module Ai
    module DapFactory
      # rubocop: disable Graphql/AuthorizeTypes -- The project field resolver authorizes
      class SoftwareFactoryStageType < ::Types::BaseObject
        graphql_name 'ProjectSoftwareFactoryStage'
        description 'An enabled stage of the software factory of a project, with the work item status it uses.'
        feature_category :dap_triggers
        authorize_granular_token parent_authorizes: [:read_code, :read_ai_catalog_software_factory]

        def self.authorization_scopes
          super + [:ai_workflows]
        end

        field :key, GraphQL::Types::String,
          null: false,
          scopes: [:api, :read_api, :ai_workflows],
          description: 'Key of the stage.'

        field :status, GraphQL::Types::String,
          null: false,
          scopes: [:api, :read_api, :ai_workflows],
          description: 'Name of the work item status of the stage, spelled as the project spells it.'
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
