# frozen_string_literal: true

module AuditEvents
  module AiAuditEvents
    class ClickHouseFinder
      # rubocop:disable CodeReuse/ActiveRecord -- Not ActiveRecord but a ClickHouse query builder
      TABLE_NAME = 'ai_audit_events'
      # `details` is the only large column, so #execute leaves it out of the dedup and
      # .with_details loads it afterwards for the rows a caller keeps.
      COLUMNS = %i[
        id workflow_id ai_governance_session_id created_at traversal_path event_name author_id ip_address
      ].freeze
      DETAILS_BATCH_SIZE = 500
      VIOLATION_ID_SQL = "any(JSONExtractUInt(details, 'compliance_violation_id')) AS violation_id"

      # `ai_audit_events` uses ReplacingMergeTree with no explicit version column.
      # Deduplication uses GROUP BY on the ORDER BY columns (traversal_path, workflow_id,
      # created_at, id) with `any()` for remaining columns since duplicates are identical.
      GROUP_BY_COLUMNS = %i[traversal_path workflow_id created_at id].freeze

      def self.counts_for_workflows(workflow_ids, min_created_at: nil, event_name: nil, traversal_path: nil)
        counts_by(:workflow_id, workflow_ids, min_created_at: min_created_at, event_name: event_name,
          traversal_path: traversal_path)
      end

      def self.counts_for_sessions(ai_governance_session_ids, min_created_at: nil, event_name: nil, traversal_path: nil)
        counts_by(:ai_governance_session_id, ai_governance_session_ids, min_created_at: min_created_at,
          event_name: event_name, traversal_path: traversal_path)
      end

      def self.counts_by(column, ids, min_created_at:, event_name:, traversal_path:)
        return {} if ids.blank?

        # Deduplicate first, then count per `column`.
        # Inner query deduplicates by primary key columns. Duplicates are identical,
        # so also grouping by `column` keeps one row per event.
        inner_builder = ClickHouse::Client::QueryBuilder.new(TABLE_NAME)
          .select(Arel.sql(column.to_s))
          .where(column => ids)
          .group(*(GROUP_BY_COLUMNS | [column]))
        inner_builder = scoped(inner_builder, event_name: event_name, traversal_path: traversal_path,
          min_created_at: min_created_at)

        query = ClickHouse::Client::QueryBuilder
          .new(TABLE_NAME)
          .select(Arel.sql(column.to_s), Arel.sql('count() AS count'))
          .from(inner_builder, TABLE_NAME)
          .group(column)

        ::ClickHouse::Client.select(query, :main)
          .each_with_object({}) { |row, hash| hash[row[column.to_s]] = row['count'] }
      end
      private_class_method :counts_by

      # @note ClickHouse has no violation status, so callers look the returned IDs up in PostgreSQL.
      def self.violation_ids_for_workflows(workflow_ids, min_created_at: nil, traversal_path: nil)
        violation_ids_by(:workflow_id, workflow_ids, min_created_at: min_created_at, traversal_path: traversal_path)
      end

      def self.violation_ids_for_sessions(ai_governance_session_ids, min_created_at: nil, traversal_path: nil)
        violation_ids_by(:ai_governance_session_id, ai_governance_session_ids, min_created_at: min_created_at,
          traversal_path: traversal_path)
      end

      def self.violation_ids_by(column, ids, min_created_at:, traversal_path:)
        return {} if ids.blank?

        inner_builder = ClickHouse::Client::QueryBuilder.new(TABLE_NAME)
          .select(Arel.sql(column.to_s), Arel.sql(VIOLATION_ID_SQL))
          .where(column => ids)
          .group(*(GROUP_BY_COLUMNS | [column]))
        event_name = ::AuditEvents::AiAuditEvent::COMPLIANCE_VIOLATION_EVENT_NAME
        inner_builder = scoped(inner_builder, event_name: event_name, traversal_path: traversal_path,
          min_created_at: min_created_at)

        query = ClickHouse::Client::QueryBuilder
          .new(TABLE_NAME)
          .select(Arel.sql(column.to_s), Arel.sql('groupUniqArray(violation_id) AS violation_ids'))
          .from(inner_builder, TABLE_NAME)
          .where(Arel::Table.new(TABLE_NAME)[:violation_id].not_eq(0))
          .group(column)

        ::ClickHouse::Client.select(query, :main)
          .each_with_object({}) { |row, hash| hash[row[column.to_s]] = row['violation_ids'].map(&:to_i) }
      end
      private_class_method :violation_ids_by

      def self.scoped(builder, event_name:, traversal_path:, min_created_at:)
        builder = builder.where(event_name: event_name) if event_name

        if traversal_path
          builder = builder.where(
            Arel::Nodes::NamedFunction.new('startsWith', [
              Arel::Table.new(TABLE_NAME)[:traversal_path], Arel::Nodes.build_quoted(traversal_path)
            ])
          )
        end

        if min_created_at.present?
          # Audit events can't predate their workflow or session, so the earliest
          # start time in the batch is a safe lower bound. The
          # `ai_audit_events` table is partitioned by `created_at`, so this
          # bound lets ClickHouse prune partitions rather than fanning out.
          builder = builder.where(
            Arel::Table.new(TABLE_NAME)[:created_at].gteq(
              min_created_at.utc.strftime('%Y-%m-%d %H:%M:%S')
            )
          )
        end

        builder
      end
      private_class_method :scoped

      # Adds `details` to rows returned by #execute.
      def self.with_details(rows)
        details = details_by_id(rows)

        rows.map { |row| row.merge('details' => details[row['id']]) }
      end

      # `details` of the given rows keyed by event id, DETAILS_BATCH_SIZE rows per query, so no caller
      # can build an IN list past ClickHouse's query size limit.
      def self.details_by_id(rows)
        rows.each_slice(DETAILS_BATCH_SIZE).each_with_object({}) do |batch, details|
          details.merge!(details_for_batch(batch))
        end
      end

      # The key columns and the `created_at` range let ClickHouse read through the primary key or a
      # projection and skip other partitions.
      def self.details_for_batch(rows)
        # rubocop:disable Database/AvoidUsingPluckWithoutLimit -- rows is an Array of at most a page of ClickHouse rows
        table = Arel::Table.new(TABLE_NAME)
        created_at = rows.pluck('created_at').minmax

        query = ClickHouse::Client::QueryBuilder.new(TABLE_NAME)
          .select(:id, :details)
          .where(
            traversal_path: rows.pluck('traversal_path').uniq,
            workflow_id: rows.pluck('workflow_id').uniq,
            ai_governance_session_id: rows.pluck('ai_governance_session_id').uniq,
            id: rows.pluck('id')
          )
          .where(table[:created_at].gteq(format_time(created_at.first)))
          .where(table[:created_at].lteq(format_time(created_at.last)))
        # rubocop:enable Database/AvoidUsingPluckWithoutLimit

        ::ClickHouse::Client.select(query, :main).to_h { |row| [row['id'], row['details']] }
      end

      def self.format_time(time)
        time.utc.strftime('%Y-%m-%d %H:%M:%S.%6N')
      end
      private_class_method :details_for_batch, :format_time

      # @note The keys lead the by_workflow_id_v2 or the by_ai_governance_session_id projection, and the
      #   created_at bound skips other partitions. traversal_path is not filtered on, since it goes stale
      #   when a project moves.
      def self.find_event(cloud_event_id:, created_at:, workflow_id: nil, ai_governance_session_id: nil)
        table = Arel::Table.new(TABLE_NAME)
        tolerance = ::AuditEvents::AiAuditEvents::Finder::CREATED_AT_TOLERANCE
        session_key = ::AuditEvents::AiAuditEvents::Finder.session_key(
          workflow_id: workflow_id, ai_governance_session_id: ai_governance_session_id
        )

        query = ClickHouse::Client::QueryBuilder.new(TABLE_NAME)
          .select(*COLUMNS, :details)
          .where(session_key.merge(id: cloud_event_id))
          .where(table[:created_at].gteq(format_time(created_at - tolerance)))
          .where(table[:created_at].lteq(format_time(created_at + tolerance)))
          .limit(1)

        ::ClickHouse::Client.select(query, :main).first
      end

      # Looks up events by exactly one of workflow or ai_governance_session_id.
      #
      # @param created_after [Time, nil] lower bound on created_at, used for partition pruning
      def initialize(workflow: nil, ai_governance_session_id: nil, created_after: nil)
        unless workflow.nil? ^ ai_governance_session_id.nil?
          raise ArgumentError, 'Provide exactly one of workflow or ai_governance_session_id'
        end

        @filter = workflow ? { workflow_id: workflow.id } : { ai_governance_session_id: ai_governance_session_id }
        @created_after = created_after
      end

      def execute
        inner_builder = ClickHouse::Client::QueryBuilder.new(TABLE_NAME)

        inner_projections = COLUMNS.map do |column|
          if GROUP_BY_COLUMNS.include?(column)
            Arel.sql(column.to_s)
          else
            Arel::Nodes::NamedFunction.new('any', [
              Arel::Table.new(TABLE_NAME)[column]
            ]).as(column.to_s)
          end
        end

        inner_query = inner_builder
          .select(*inner_projections)
          .where(@filter)
          .group(*GROUP_BY_COLUMNS)

        if @created_after
          inner_query = inner_query.where(
            Arel::Table.new(TABLE_NAME)[:created_at].gteq(@created_after.utc.strftime('%Y-%m-%d %H:%M:%S'))
          )
        end

        ClickHouse::Client::QueryBuilder
          .new(TABLE_NAME)
          .select(*COLUMNS)
          .from(inner_query, TABLE_NAME)
          .order(:created_at, :desc)
          .order(:id, :desc)
      end
      # rubocop:enable CodeReuse/ActiveRecord
    end
  end
end
