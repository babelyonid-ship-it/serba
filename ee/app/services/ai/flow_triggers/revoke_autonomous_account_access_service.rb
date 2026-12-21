# frozen_string_literal: true

module Ai
  module FlowTriggers
    # The account keeps no project access once nothing points at it. Triggers
    # may share an account, so only drop membership when none remain.
    class RevokeAutonomousAccountAccessService
      include ::Ai::Catalog::Loggable

      def initialize(service_account:, project:, current_user:, item_consumer: nil)
        @service_account = service_account
        @project = project
        @current_user = current_user
        @item_consumer = item_consumer
      end

      def execute
        return ServiceResponse.success if project.nil? || !service_account&.service_account?
        return ServiceResponse.success if still_used?

        begin
          ::Ai::ServiceAccountMemberRemoveService.new(current_user, project, service_account).execute

          # The remove service reports success unconditionally, so confirm the
          # membership is actually gone rather than trusting the response.
          project.project_members.reset
          return ServiceResponse.success if project.member(service_account).nil?
        rescue StandardError => e
          ::Gitlab::ErrorTracking.track_exception(e, project_id: project.id, service_account_id: service_account.id)
        end

        ai_catalog_logger.context(consumer: item_consumer).warn(
          message: 'Failed to revoke the autonomous service account project access',
          Labkit::Fields::GL_PROJECT_ID => project.id,
          service_account_id: service_account.id
        )

        ServiceResponse.error(message: 'Failed to revoke the autonomous service account project access')
      end

      private

      attr_reader :service_account, :project, :current_user, :item_consumer

      def still_used?
        ::Ai::FlowTrigger.for_autonomous_service_account(service_account, project).exists?
      end
    end
  end
end
