# frozen_string_literal: true

module EE
  module ProtectedTags # rubocop:disable Gitlab/BoundedContexts -- Overriding existing file
    module DestroyService
      extend ::Gitlab::Utils::Override

      private

      override :destroy_protected_tag
      def destroy_protected_tag(protected_tag)
        auditor = ::Repositories::ProtectedTagAuditor.new(current_user, protected_tag)
        return super unless auditor.audit_enabled?

        # Taken before the removal, which deletes the access levels with the tag.
        previous = ::Repositories::ProtectedTagAuditor.snapshot(protected_tag)

        super.tap do |destroyed|
          next unless destroyed

          auditor.removed(previous)
        end
      end
    end
  end
end
