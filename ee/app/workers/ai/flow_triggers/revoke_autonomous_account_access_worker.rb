# frozen_string_literal: true

module Ai
  module FlowTriggers
    # Revokes autonomous account access for triggers that a cascading delete removed,
    # which skips the revocation that FlowTriggers::DestroyService does.
    class RevokeAutonomousAccountAccessWorker
      include ApplicationWorker

      feature_category :dap_triggers
      data_consistency :delayed
      urgency :low
      idempotent!
      deduplicate :until_executed, including_scheduled: true
      concurrency_limit -> { 20 }

      defer_on_database_health_signal :gitlab_main, %i[members project_authorizations], 10.minutes

      BATCH_SIZE = 100
      BATCH_DELAY = 30.seconds

      RevocationError = Class.new(StandardError)

      # @note Call inside the transaction, before the cascading delete. Queues once every open transaction commits.
      def self.revoke_after_commit(current_user_id, item_consumers)
        account_project_ids = ::Ai::FlowTrigger.autonomous_account_project_ids(item_consumers)
        return if account_project_ids.empty?

        ActiveRecord.after_all_transactions_commit do
          bulk_perform_for(current_user_id, account_project_ids)
        end
      end

      # @note Batches limit the queue size; concurrency_limit limits the membership work running at once.
      def self.bulk_perform_for(current_user_id, account_project_ids)
        return if account_project_ids.empty?

        args_list = account_project_ids.uniq.map { |account_id, project_id| [current_user_id, account_id, project_id] }

        bulk_perform_in(1.second, args_list, batch_size: BATCH_SIZE, batch_delay: BATCH_DELAY)
      end

      # @note Without the user, for example after it is deleted, the membership is removed as the system.
      def perform(current_user_id, service_account_id, project_id)
        response = RevokeAutonomousAccountAccessService.new(
          service_account: User.find_by_id(service_account_id),
          project: Project.find_by_id(project_id),
          current_user: User.find_by_id(current_user_id)
        ).execute

        raise RevocationError, response.message if response.error?
      end
    end
  end
end
