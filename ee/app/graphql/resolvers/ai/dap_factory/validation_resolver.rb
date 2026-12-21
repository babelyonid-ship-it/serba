# frozen_string_literal: true

module Resolvers
  module Ai
    module DapFactory
      class ValidationResolver < BaseResolver
        alias_method :project, :object

        type ::Types::Ai::DapFactory::ValidationResultType, null: true

        authorize :read_ai_catalog_software_factory
        authorizes_object!
        authorize_granular_token permissions: :read_ai_catalog_software_factory, boundary: :itself,
          boundary_type: :project

        argument :content, GraphQL::Types::String,
          required: true,
          description: 'Content of a DAP Software Factory configuration file.'

        def resolve(content:)
          return unless ::Gitlab::Ai::SoftwareFactory.available?(project)

          ::Ai::DapFactory::ConfigurationFile.validate(project, content)
        end
      end
    end
  end
end
