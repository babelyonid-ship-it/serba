# frozen_string_literal: true

module ComplianceManagement
  module ComplianceRequirements
    class CompositeIdentityServiceAccountsFinder
      def initialize(project)
        @project = project
      end

      # rubocop:disable CodeReuse/ActiveRecord -- User is an omniscient class, so the filter lives here
      def execute
        project.authorized_users.service_account.where(composite_identity_enforced: true)
      end
      # rubocop:enable CodeReuse/ActiveRecord

      private

      attr_reader :project
    end
  end
end
