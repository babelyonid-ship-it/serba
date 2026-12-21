# frozen_string_literal: true

module AuditEvents
  module AiAuditEvents
    class Finder
      # The time a caller recorded for an event can differ in precision from the stored one.
      CREATED_AT_TOLERANCE = 1.second

      # rubocop:disable CodeReuse/Finder -- Dispatches to a PG- or ClickHouse-backed finder
      # @note created_at may differ from the stored time by up to CREATED_AT_TOLERANCE.
      #   Returns a record from PostgreSQL or a row from ClickHouse.
      #   Takes exactly one of workflow_id and ai_governance_session_id.
      def self.find_event(cloud_event_id:, created_at:, workflow_id: nil, ai_governance_session_id: nil)
        finder = if ::Gitlab::ClickHouse.globally_enabled_for_analytics?
                   ::AuditEvents::AiAuditEvents::ClickHouseFinder
                 else
                   ::AuditEvents::AiAuditEvents::PostgresqlFinder
                 end

        finder.find_event(
          cloud_event_id: cloud_event_id,
          created_at: created_at,
          workflow_id: workflow_id,
          ai_governance_session_id: ai_governance_session_id
        )
      end

      def self.session_key(workflow_id:, ai_governance_session_id:)
        unless workflow_id.nil? ^ ai_governance_session_id.nil?
          raise ArgumentError, 'Provide exactly one of workflow_id or ai_governance_session_id'
        end

        { workflow_id: workflow_id, ai_governance_session_id: ai_governance_session_id }.compact
      end

      # @param workflow [Ai::DuoWorkflows::Workflow]
      # @param created_after [Time, nil] excludes events created before it, which lets both stores prune partitions
      def initialize(workflow:, created_after: nil)
        @workflow = workflow
        @created_after = created_after
      end

      def execute
        if ::Gitlab::ClickHouse.globally_enabled_for_analytics?
          ::AuditEvents::AiAuditEvents::ClickHouseFinder.new(workflow: @workflow, created_after: @created_after).execute
        else
          ::AuditEvents::AiAuditEvents::PostgresqlFinder.new(workflow: @workflow, created_after: @created_after).execute
        end
      end
      # rubocop:enable CodeReuse/Finder
    end
  end
end
