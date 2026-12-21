# frozen_string_literal: true

module EE
  module ProtectedTags # rubocop:disable Gitlab/BoundedContexts -- Overriding existing file
    module UpdateService
      extend ::Gitlab::Utils::Override

      private

      override :update_protected_tag
      def update_protected_tag(protected_tag)
        auditor = ::Repositories::ProtectedTagAuditor.new(current_user, protected_tag)
        return super unless auditor.audit_enabled?

        # Taken before the update, which changes the access levels in place.
        previous = ::Repositories::ProtectedTagAuditor.snapshot(protected_tag)

        super.tap do |updated|
          next unless updated

          auditor.updated(previous)
        end
      end
    end
  end
end
