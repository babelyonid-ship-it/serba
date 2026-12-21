# frozen_string_literal: true

module EE
  module ProtectedTags # rubocop:disable Gitlab/BoundedContexts -- Overriding existing file
    module CreateService
      extend ::Gitlab::Utils::Override

      override :execute
      def execute
        super.tap do |protected_tag|
          next unless protected_tag.persisted?

          auditor = ::Repositories::ProtectedTagAuditor.new(current_user, protected_tag)
          auditor.created if auditor.audit_enabled?
        end
      end
    end
  end
end
