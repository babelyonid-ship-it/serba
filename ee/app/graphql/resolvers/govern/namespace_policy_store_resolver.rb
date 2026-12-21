# frozen_string_literal: true

module Resolvers
  module Govern
    class NamespacePolicyStoreResolver < BaseResolver
      type ::Types::Govern::PolicyStoreType, null: true

      def resolve
        container = policy_store_container
        container if container&.policy_store_experiment_active?
      end

      private

      # @note Child resolvers support Group and Project only, so a project namespace maps to its project.
      def policy_store_container
        case object
        when ::Group then object
        when ::Namespaces::ProjectNamespace then object.project
        end
      end
    end
  end
end
