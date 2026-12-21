# frozen_string_literal: true

module Authz
  module GranularScopes
    # Boundary rule for user-owned applications. A personal_projects scope would fix the owner's namespace,
    # and every user who authorizes the application would get a token bound to the owner's personal projects
    # instead of their own, so it is refused.
    class UserApplicationBoundaryRule < ReadBoundaryRule
      ALLOWED_ACCESS = (GranularScope::Access::LEVELS.keys - [GranularScope::Access::PERSONAL_PROJECTS]).freeze

      def allowed_access?(access)
        ALLOWED_ACCESS.include?(access&.to_sym)
      end

      # @raise [AccessNotAllowedError]
      def personal_projects_namespace
        raise AccessNotAllowedError
      end
    end
  end
end
