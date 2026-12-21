# frozen_string_literal: true

module Ai
  module Governance
    # Keeps AI Governance settings in line with Store AI audit events until
    # https://gitlab.com/gitlab-org/gitlab/-/work_items/644698 removes it.
    module SyncsWithAuditEventStorage
      extend ActiveSupport::Concern

      def self.synced_settings(storage)
        return [] if storage.nil?

        settings = ::Ai::Governance::SubSettings::SETTINGS.dup
        settings.unshift(:ai_governance_enabled) if storage
        settings
      end

      included do
        # These run after the cascading before_save callbacks, which would reset explicit values to NULL.
        # Create is covered because a project's settings row can be first inserted by a storage change.
        before_create :sync_ai_governance_with_audit_event_storage,
          if: :will_save_change_to_ai_audit_events_storage_enabled?
        before_update :sync_ai_governance_with_audit_event_storage,
          if: :will_save_change_to_ai_audit_events_storage_enabled?
      end

      private

      def sync_ai_governance_with_audit_event_storage
        storage = self[:ai_audit_events_storage_enabled]

        SyncsWithAuditEventStorage.synced_settings(storage).each do |setting|
          next if will_save_change_to_attribute?(setting)
          next if ai_governance_sync_locked?(setting)

          write_attribute(setting, storage)
          clear_memoization(setting)
        end
      end

      def ai_governance_sync_locked?(setting)
        public_send(:"#{setting}_locked?") # rubocop:disable GitlabSecurity/PublicSend -- fixed list of setting names
      end
    end
  end
end
