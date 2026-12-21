# frozen_string_literal: true

module DependencyManagement
  module SecurityUpdate
    module BatchUpdates
      # @note A batch relies on exact-version dismissals, so that flag must be on too.
      def self.enabled?(project:, configuration:)
        configuration[:batch_updates] == true &&
          Feature.enabled?(:dependency_management_batch_updates, project) &&
          Feature.enabled?(:dependency_management_exact_version_dismissals, project)
      end
    end
  end
end
