# frozen_string_literal: true

module Resolvers
  module Ai
    module DapFactory
      class SoftwareFactoryStagesResolver < BaseResolver
        feature_category :dap_triggers

        alias_method :project, :object

        type [::Types::Ai::DapFactory::SoftwareFactoryStageType], null: false

        authorize_granular_token permissions: [:read_code, :read_ai_catalog_software_factory],
          boundary: :itself, boundary_type: :project

        def self.authorization_scopes
          super + [:ai_workflows]
        end

        def resolve
          return [] unless allowed? && ::Gitlab::Ai::SoftwareFactory.available?(project)

          ::Ai::DapFactory::StageStatuses.new(project).to_h.map { |key, status| { key: key, status: status } }
        end

        private

        def allowed?
          # `authorizes_object!` would null the whole project, as this field is non-null.
          Ability.allowed?(current_user, :read_code, project) &&
            Ability.allowed?(current_user, :read_ai_catalog_software_factory, project)
        end
      end
    end
  end
end
