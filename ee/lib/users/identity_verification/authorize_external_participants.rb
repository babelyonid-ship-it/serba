# frozen_string_literal: true

module Users
  module IdentityVerification
    class AuthorizeExternalParticipants
      include Gitlab::Utils::StrongMemoize

      GRANDFATHERED_BEFORE = Time.utc(2026, 12, 10).freeze

      attr_reader :user, :root_namespace

      def self.for_project(user:, project:)
        new(user: user, root_namespace: project.root_namespace)
      end

      def initialize(user:, root_namespace:)
        @user = user
        @root_namespace = root_namespace
      end

      def identity_verification_required?
        return false unless user
        return false unless enforced?
        return false if paid_namespace?
        return true if unverifiable_creator?
        return false if grandfathered?

        !verifying_user.identity_verified?
      end

      def error_response
        log_refusal

        ServiceResponse.error(message: error_message, reason: :identity_verification_required)
      end

      private

      def log_refusal
        ::Gitlab::AppLogger.info(
          ::Labkit::Fields::LOG_MESSAGE => 'Identity verification required to add external email participants',
          ::Labkit::Fields::CLASS_NAME => self.class.name,
          ::Labkit::Fields::GL_USER_ID => user.id,
          ::Labkit::Fields::GL_ROOT_NAMESPACE_ID => root_namespace.id,
          plan: root_namespace.actual_plan_name
        )
      end

      def error_message
        url = ::Gitlab::Routing.url_helpers.identity_verification_url

        if unverifiable_creator?
          s_('ServiceDesk|This service account cannot add external email participants because the user ' \
            'who created it cannot be identity verified. Use a service account created by a verified user.')
        elsif user.service_account?
          format(
            s_('ServiceDesk|To add external email participants with this service account, ' \
              'the user who created it must verify their identity at %{url}. Then try again.'),
            url: url
          )
        else
          format(
            s_('ServiceDesk|You must verify your identity to add external email participants. ' \
              'Verify your identity at %{url} and try again.'),
            url: url
          )
        end
      end

      def enforced?
        ::Gitlab::Saas.feature_available?(:identity_verification) &&
          ::Feature.enabled?(:service_desk_external_participants_identity_verification, root_namespace)
      end

      def grandfathered?
        verifying_user.created_at < GRANDFATHERED_BEFORE
      end

      def verifying_user
        user.service_account? ? user.created_by : user
      end
      strong_memoize_attr :verifying_user

      def unverifiable_creator?
        return false unless user.service_account?

        verifying_user.nil? || verifying_user.banned? || !verifying_user.human?
      end

      def paid_namespace?
        root_namespace.actual_plan.paid_excluding_trials?(exclude_oss: true)
      end
    end
  end
end
