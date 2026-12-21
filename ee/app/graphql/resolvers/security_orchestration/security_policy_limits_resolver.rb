# frozen_string_literal: true

module Resolvers
  module SecurityOrchestration # rubocop:disable Gitlab/BoundedContexts -- Existing module
    class SecurityPolicyLimitsResolver < BaseResolver
      authorize_granular_token permissions: :read_security_policy,
        boundaries: [
          { boundary: :itself, boundary_type: :project },
          { boundary: :project, boundary_type: :project },
          { boundary: :itself, boundary_type: :group }
        ]

      type Types::SecurityOrchestration::SecurityPolicyLimitsType, null: true
      calls_gitaly!

      def resolve
        case object
        when ::Group then object
        when ::Namespaces::ProjectNamespace then object.project
        end
      end
    end
  end
end
