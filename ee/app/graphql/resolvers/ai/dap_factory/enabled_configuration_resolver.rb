# frozen_string_literal: true

module Resolvers
  module Ai
    module DapFactory
      class EnabledConfigurationResolver < BaseResolver
        feature_category :dap_triggers

        alias_method :project, :object

        type ::Types::Ai::Catalog::SoftwareFactoryConfigurationType, null: true

        authorize :read_ai_catalog_software_factory
        authorizes_object!
        authorize_granular_token permissions: [:read_ai_catalog_software_factory, :read_ai_catalog_item],
          boundary: :itself, boundary_type: :project

        def self.authorization_scopes
          super + [:ai_workflows]
        end

        def resolve
          enabled = ::Ai::DapFactory::EnabledConfiguration.for_project(project)
          return unless enabled && Ability.allowed?(current_user, :read_ai_catalog_item, enabled.consumer.item)

          enabled.configuration
        end
      end
    end
  end
end
