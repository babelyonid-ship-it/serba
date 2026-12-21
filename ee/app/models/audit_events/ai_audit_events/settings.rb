# frozen_string_literal: true

module AuditEvents
  module AiAuditEvents
    # The settings that decide whether AI audit events are stored or streamed.
    module Settings
      # @note Doesn't read ai_governance_session_gate. Callers apply the rule only with the flag on.
      def self.captured?(project_or_namespace, source:)
        return false unless project_or_namespace
        return false unless ::Ai::Governance::AgentGovernance.enabled_for?(project_or_namespace)

        setting = ::Ai::Governance::SubSettings.setting_for(source)
        return false unless setting
        return true unless ::Ai::Governance::SubSettings::CAPTURE_SETTINGS.include?(setting)

        project_or_namespace.public_send(setting) == true # rubocop:disable GitlabSecurity/PublicSend -- setting names from a frozen constant
      end

      # @note With the session gate on, a source with no AI Governance sub-setting is never stored.
      def self.storage_enabled?(project_or_namespace, source:)
        return false unless project_or_namespace

        unless ::Ai::Governance::AgentGovernance.session_gate_enabled?(project_or_namespace)
          return project_or_namespace.ai_audit_events_storage_enabled == true
        end

        return false unless ::Ai::Governance::AgentGovernance.enabled_for?(project_or_namespace)

        setting = ::Ai::Governance::SubSettings.setting_for(source)
        return false unless setting

        project_or_namespace.public_send(setting) == true # rubocop:disable GitlabSecurity/PublicSend -- setting names from a frozen constant
      end

      # @note Streaming doesn't depend on the DAP and MCP sub-settings, so a group can stream without storing.
      def self.streaming_enabled?(project_or_namespace, source:)
        return false unless project_or_namespace
        return false unless organization_streaming_enabled?(project_or_namespace.organization)
        return true unless ::Ai::Governance::AgentGovernance.session_gate_enabled?(project_or_namespace)

        captured?(project_or_namespace, source: source)
      end

      def self.stored_or_streamed?(project_or_namespace, source:)
        storage_enabled?(project_or_namespace, source: source) ||
          streaming_enabled?(project_or_namespace, source: source)
      end

      # @note An event without a governance session comes from a Duo workflow. The block returns the
      #   session's source, so a caller that batches events can load all sources in one query.
      def self.event_source(governance_session_id:)
        return :gitlab_duo if governance_session_id.blank?

        yield governance_session_id
      end

      def self.organization_streaming_enabled?(organization)
        return false unless organization

        !!::Ai::Setting.for_organization_read_only(organization).ai_audit_events_streaming_enabled
      end

      private_class_method :organization_streaming_enabled?
    end
  end
end
