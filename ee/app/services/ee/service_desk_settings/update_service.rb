# frozen_string_literal: true

module EE
  module ServiceDeskSettings # rubocop:disable Gitlab/BoundedContexts -- existing non-EE module is not bounded
    module UpdateService
      extend ::Gitlab::Utils::Override

      private

      override :audit_changes
      def audit_changes(settings)
        ::ServiceDesk::ServiceDeskSettingChangesAuditor.new(current_user, settings, project).execute
      end
    end
  end
end
