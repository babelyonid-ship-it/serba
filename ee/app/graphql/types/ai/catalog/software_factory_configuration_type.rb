# frozen_string_literal: true

module Types
  module Ai
    module Catalog
      # rubocop: disable Graphql/AuthorizeTypes -- The parent version, or the project field resolver, authorizes
      class SoftwareFactoryConfigurationType < ::Types::BaseObject
        graphql_name 'AiCatalogSoftwareFactoryConfiguration'
        description 'Configuration of an AI catalog Software Factory version.'
        authorize_granular_token parent_authorizes: :read_ai_catalog_item

        AI_WORKFLOW_SCOPES = [:api, :read_api, :ai_workflows].freeze
        private_constant :AI_WORKFLOW_SCOPES

        def self.authorization_scopes
          super + [:ai_workflows]
        end

        field :definition_version, GraphQL::Types::Int,
          null: true,
          description: 'Version of the Software Factory definition the configuration was checked against.'

        field :max_fix_runs, GraphQL::Types::Int,
          null: true,
          scopes: AI_WORKFLOW_SCOPES,
          description: 'Maximum number of fix runs after a review. Null when the configuration does not set it, ' \
            "and the default of #{::Ai::FlowTriggers::FixLoop::Config::DEFAULT_MAX_FIX_RUNS} applies."

        field :plan_approved_status, GraphQL::Types::String,
          null: true,
          scopes: AI_WORKFLOW_SCOPES,
          description: 'Work item status that marks the plan as approved.'

        field :reviewer, GraphQL::Types::String,
          null: true,
          scopes: AI_WORKFLOW_SCOPES,
          description: 'Username of the reviewer whose verdict the review stage waits for. ' \
            'Null when the configuration does not set one, and the review stage uses GitLab Duo Code Review.'

        field :stages, [::Types::Ai::Catalog::SoftwareFactoryStageType],
          null: false,
          scopes: AI_WORKFLOW_SCOPES,
          description: 'Stages of the Software Factory.'

        def max_fix_runs
          object.review.max_fix_runs
        end

        def reviewer
          object.review.reviewer
        end
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
