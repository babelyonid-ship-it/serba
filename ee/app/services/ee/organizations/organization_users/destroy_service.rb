# frozen_string_literal: true

module EE
  module Organizations
    module OrganizationUsers
      module DestroyService
        extend ::Gitlab::Utils::Override

        private

        override :log_removal
        def log_removal(removed_count)
          super

          ::Gitlab::Audit::Auditor.audit(audit_context(removed_count))
        end

        def audit_context(removed_count)
          {
            name: 'organization_user_removed',
            author: current_user,
            scope: ::Gitlab::Audit::InstanceScope.new,
            target: organization_user.user,
            message: "Removed user from organization '#{organization_user.organization.name}'",
            additional_details: {
              organization_id: organization_user.organization_id,
              organization_name: organization_user.organization.name,
              removed_memberships_count: removed_count
            }
          }
        end
      end
    end
  end
end
