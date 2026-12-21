# frozen_string_literal: true

module Ai
  module DuoSettings
    # Clears an admin-locked `duo_availability` override from a namespace.
    #
    # Resetting `duo_features_enabled` to nil lets the existing cascading
    # reader re-resolve the value from the parent group or the instance on the
    # next read. `lock_duo_features_enabled` is NOT NULL, so it is unlocked by
    # writing `false` rather than nil; a lock is inherently boolean.
    #
    # The lock is cleared before nilling `duo_features_enabled` because the
    # cascading `lock_#{attr}=` writer copies the resolved ancestor value into
    # the column whenever it is nil, which would freeze the value and defeat
    # re-resolution.
    class ClearNamespaceOverrideService
      # @param sync_foundational_flows [Boolean] false when the caller syncs this namespace or an ancestor itself
      def initialize(namespace:, current_user:, sync_foundational_flows: true)
        @namespace = namespace
        @current_user = current_user
        @sync_foundational_flows = sync_foundational_flows
      end

      def execute
        unless Ability.allowed?(current_user, :lock_namespace_duo_feature, namespace)
          return ServiceResponse.error(
            message: _('You are not authorized to clear the GitLab Duo availability override.'),
            reason: :forbidden
          )
        end

        previous_availability = namespace_setting.duo_availability

        if ancestor_locked?
          reset_under_ancestor_lock
        else
          namespace_setting.lock_duo_features_enabled = false
          namespace_setting.duo_features_enabled = nil
          namespace_setting.admin_locked_duo_features_enabled = false
          namespace_setting.save!
        end

        # SetNamespaceOverrideService(clear_descendants: true) invokes this
        # service inside its own transaction; auditing inline would record
        # events for clears that a later rollback reverts. Deferring to
        # after-commit drops the audit on rollback, and runs it immediately
        # when no transaction is open (the standalone case).
        ActiveRecord.after_all_transactions_commit do
          audit_override_cleared(previous_availability)
          sync_amazon_q_integration
          sync_foundational_flows if @sync_foundational_flows
        end

        ServiceResponse.success(payload: { namespace_setting: namespace_setting })
      rescue ActiveRecord::RecordInvalid => e
        ServiceResponse.error(message: e.record.errors.full_messages.join(', '))
      end

      private

      attr_reader :namespace, :current_user

      def namespace_setting
        @namespace_setting ||= namespace.namespace_settings
      end

      # A reloaded group: when SetNamespaceOverrideService clears descendants inside its transaction, this
      # setting's cascading memos were filled before the parent lock existed and would resolve the old state.
      def sync_amazon_q_integration
        response = ::Ai::AmazonQ::SyncGroupIntegrationService.new(namespace.reset).execute
        return unless response.error?

        Gitlab::AppLogger.warn(message: 'Amazon Q integration sync failed', group_id: namespace.id,
          error: response.message)
      end

      # Duo availability decides which projects may have foundational flows.
      def sync_foundational_flows
        ::Ai::Catalog::Flows::CascadeSyncFoundationalFlowsWorker.perform_async_from_start(namespace.id, current_user.id)
      end

      def ancestor_locked?
        ::NamespaceSetting.effective_duo_features_enabled_locked_ancestor(
          namespace.ancestor_ids(hierarchy_order: :asc)
        ).present?
      end

      # The cascading validations reject any change under an ancestor lock, but this reset only
      # makes the namespace inherit that lock's value again.
      def reset_under_ancestor_lock
        namespace_setting.update_columns(
          lock_duo_features_enabled: false,
          duo_features_enabled: nil,
          admin_locked_duo_features_enabled: false,
          updated_at: Time.current
        )
        namespace_setting.clear_memoization(:duo_features_enabled)
        namespace_setting.clear_memoization(:duo_features_enabled_locked_ancestor)
      end

      def audit_override_cleared(previous_availability)
        audit_context = {
          name: 'admin_override_cleared_for_namespace_duo_availability',
          author: current_user,
          scope: namespace,
          target: namespace,
          message: "Admin cleared duo_availability override (was '#{previous_availability}') " \
            "for namespace '#{namespace.full_path}'"
        }

        ::Gitlab::Audit::Auditor.audit(audit_context)
      end
    end
  end
end
