# frozen_string_literal: true

module Ai
  module FlowTriggers
    # Blocks the dedicated account (the service account GitLab created for one automation) that an automation no
    # longer uses. The account comes from the automation, not from the caller, and this service checks the current
    # user's permission unless a caller that has already authorized the change skips the check.
    class BlockDedicatedServiceAccountService
      include Gitlab::Utils::StrongMemoize
      include ::Ai::Catalog::Loggable

      ERROR_REASON_BLOCK_FAILED = :service_account_block_failed
      BLOCK_FAILED_LOG_MESSAGE = 'Failed to block the dedicated service account'

      # `execute!` raises this error when the block fails or the current user isn't allowed to change the
      # automation, so a caller that blocks inside its own transaction has that transaction undone. The error
      # carries the response the caller returns after rescuing it.
      class BlockFailedError < StandardError
        attr_reader :response

        def initialize(response)
          @response = response
          super(response.message)
        end
      end

      def initialize(trigger, current_user:, skip_authorization: false)
        @trigger = trigger
        @current_user = current_user
        @skip_authorization = skip_authorization
      end

      # @note The transaction around this call must be the outermost one. In a nested transaction, a caller that
      #   rescues `BlockFailedError` lets the outer transaction save its change without the block.
      def execute!
        response = block_dedicated_account
        raise BlockFailedError, response if response.error?

        response
      end

      private

      attr_reader :trigger, :current_user, :skip_authorization

      def block_dedicated_account
        return unauthorized_error unless skip_authorization || allowed_to_change_automation?
        return ServiceResponse.success(message: 'Nothing to block.') if nothing_to_block?

        response = ServiceResponse.from_legacy_hash(::Users::BlockService.new(current_user).execute(dedicated_account))
        return response if response.success?

        log_block_failure(response.message)
        block_failed_error
      rescue StandardError => e
        ::Gitlab::ErrorTracking.track_exception(e, flow_trigger_id: trigger.id)
        log_block_exception(e)
        block_failed_error
      end

      def dedicated_account
        trigger.dropped_autonomous_service_account
      end
      strong_memoize_attr :dedicated_account

      # @note GitLab creates every dedicated account through the automation's project, with composite identity
      #   off. An account that doesn't match, such as a flow's shared service account or one a group created,
      #   isn't this automation's dedicated account, so this service leaves it alone.
      def nothing_to_block?
        dedicated_account.nil? ||
          !dedicated_account.service_account? ||
          dedicated_account.blocked? ||
          dedicated_account.composite_identity_enforced? ||
          !dedicated_account.sa_provisioned_for_project?(trigger.project) ||
          ::Ai::FlowTrigger.autonomous_service_account_in_use?(dedicated_account)
      end

      def allowed_to_change_automation?
        permission = trigger.destroyed? ? :delete_ai_flow_trigger : :update_ai_flow_trigger

        Ability.allowed?(current_user, permission, trigger)
      end

      def log_block_failure(message)
        ai_catalog_logger.context(consumer: trigger.ai_catalog_item_consumer).warn(
          message: BLOCK_FAILED_LOG_MESSAGE,
          Labkit::Fields::GL_PROJECT_ID => trigger.project_id,
          flow_trigger_id: trigger.id,
          Labkit::Fields::ERROR_MESSAGE => message
        )
      end

      # @note A database error aborts the transaction, so every later query fails. This log uses only values that
      #   are already loaded, and sets no consumer context, because the logger loads the consumer's item from it.
      def log_block_exception(error)
        ai_catalog_logger.warn(
          message: BLOCK_FAILED_LOG_MESSAGE,
          Labkit::Fields::GL_PROJECT_ID => trigger.project_id,
          flow_trigger_id: trigger.id,
          Labkit::Fields::ERROR_TYPE => error.class.name,
          Labkit::Fields::ERROR_MESSAGE => error.message
        )
      end

      def block_failed_error
        ServiceResponse.error(
          message: s_("AICatalog|The automation could not be updated or deleted because its service " \
            'account could not be blocked. Try again or contact your administrator.'),
          reason: ERROR_REASON_BLOCK_FAILED
        )
      end

      def unauthorized_error
        ServiceResponse.error(message: s_('AICatalog|You have insufficient permissions'),
          reason: BaseService::ERROR_REASON_UNAUTHORIZED)
      end
    end
  end
end
