# frozen_string_literal: true

module Users
  module IdentityVerification
    Error = Class.new(StandardError)

    class AuthorizeCi
      ERROR_MESSAGE = 'Identity verification is required in order to run CI jobs'

      attr_reader :user, :project

      def initialize(user:, project:)
        @user = user
        @project = project
      end

      def authorize_run_jobs!
        return unless user
        return unless project.shared_runners_enabled

        authorize_identity_verification!
      end

      def user_can_run_jobs?
        return true unless project.shared_runners_enabled

        identity_verified?
      end

      def user_can_enable_shared_runners?
        identity_verified?
      end

      private

      def authorize_identity_verification!
        return if identity_verified?

        ci_access_denied!(identity_verification_error_message)
      end

      def identity_verification_error_message
        case user.bot_identity_verification_failure_reason
        when :creator_unverified
          "#{ERROR_MESSAGE}. The user who created #{user.username} must verify their account."
        when :creator_unavailable
          "#{ERROR_MESSAGE}. The user who created #{user.username} can't verify their account. " \
            "A verified user must create a new #{bot_type}."
        when :namespace_owner_unverified
          "#{ERROR_MESSAGE}. An Owner of the top-level group or personal namespace must verify their account."
        else
          ERROR_MESSAGE
        end
      end

      def identity_verified?
        return true unless identity_verification_enabled_for_ci?
        return true if user.identity_verified?

        !project_requires_verified_user?
      end

      def bot_type
        user.service_account? ? 'service account' : 'access token'
      end

      def identity_verification_enabled_for_ci?
        ::Gitlab::CurrentSettings.ci_requires_identity_verification_on_free_plan
      end

      def project_requires_verified_user?
        root_namespace = project.root_namespace
        return false if root_namespace.actual_plan.paid_excluding_trials?(exclude_oss: true)

        ci_usage = root_namespace.ci_minutes_usage
        return false if ci_usage.quota_enabled? && ci_usage.quota.any_purchased?

        true
      end

      def ci_access_denied!(message)
        log_ci_access_denied

        raise ::Users::IdentityVerification::Error, message
      end

      def log_ci_access_denied
        ::Gitlab::AppLogger.info(
          message: ERROR_MESSAGE,
          class: self.class.name,
          project_path: project.full_path,
          user_id: user.id,
          user_type: user.user_type,
          created_by_id: user.created_by_id,
          identity_verification_failure_reason: user.bot_identity_verification_failure_reason,
          plan: project.root_namespace.actual_plan_name
        )
      end
    end
  end
end
