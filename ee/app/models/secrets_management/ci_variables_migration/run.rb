# frozen_string_literal: true

module SecretsManagement
  module CiVariablesMigration
    class Run < ApplicationRecord
      # A running job touches the run at least once per item, so no touch for this long most likely means its jobs died.
      STALE_AFTER = 15.minutes

      self.table_name = 'secrets_manager_variable_migration_runs'

      belongs_to :namespace, optional: false
      belongs_to :user, optional: true
      has_many :items, class_name: 'SecretsManagement::CiVariablesMigration::Item', inverse_of: :run

      enum :state, { running: 0, finished: 1 }

      def self.for_namespace(namespace)
        find_by(namespace: namespace)
      end

      def stale?
        running? && updated_at < STALE_AFTER.ago
      end

      # @note Call with the run locked.
      def interrupt_creating_items!
        items.with_state(:creating).update_all(state: :failed, failure_reason: :interrupted, updated_at: Time.current)
      end

      # @note Call with the run locked. Touching the run is its heartbeat.
      def claim_next_item!
        item = items.with_state(:waiting).order_by_id_asc.first
        item&.update!(state: :creating)
        touch
        item
      end

      # @note Call with the run locked. Returns false, and changes nothing, unless each ID is a failed item of the run.
      #   A stale run's jobs died, so its unfinished items fail as interrupted and only the selected ones go on.
      def retry_failed_items!(item_ids)
        failed = items.id_in(item_ids).with_state(:failed)
        return false unless failed.count == item_ids.size

        close!(failure_reason: :interrupted) if stale?
        failed.update_all(state: :waiting, failure_reason: nil, updated_at: Time.current)
        true
      end

      def waiting_items?
        items.with_state(:waiting).exists?
      end

      def close!(failure_reason:)
        transaction do
          items.with_state(%i[waiting creating])
            .update_all(state: :failed, failure_reason: failure_reason, updated_at: Time.current)
          finished!
        end
      end
    end
  end
end
