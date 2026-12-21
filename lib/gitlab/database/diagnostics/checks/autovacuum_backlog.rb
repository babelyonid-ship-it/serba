# frozen_string_literal: true

module Gitlab
  module Database
    module Diagnostics
      module Checks
        class AutovacuumBacklog < Base
          TABLES_LIMIT = 20

          # A steadily written table is vacuumed soon after it passes its threshold, so this many
          # times the threshold takes a bulk change or an autovacuum that is not keeping up.
          OVERDUE_URGENCY = 3

          MIN_DEAD_TUPLES = 10_000

          # reloptions are 'name=value' strings; NULL when the table does not set the parameter.
          STORAGE_PARAMETER_SQL = <<~SQL.chomp
            (SELECT split_part(opt, '=', 2) FROM unnest(c.reloptions) opt WHERE split_part(opt, '=', 1) = '%<name>s')
          SQL

          # The table's own storage parameter when set, else the server setting of the same
          # name; NULL for a setting this PostgreSQL version does not have.
          EFFECTIVE_SETTING_SQL = "COALESCE(#{STORAGE_PARAMETER_SQL}, current_setting('%<name>s', true))".freeze

          # PostgreSQL's own rule (relation_needs_vacanalyze): thresholds are float4 and built on
          # pg_class.reltuples, with -1 (never vacuumed or analyzed) taken as 0. Read from pg_class,
          # not pg_stat_user_tables: the view reads pg_class again and joins every index.
          BACKLOG_SQL = <<~SQL
            WITH backlog AS (
              SELECT c.oid,
                n.nspname AS schema_name,
                c.relname AS table_name,
                c.reltuples,
                pg_stat_get_dead_tuples(c.oid) AS dead_tuples,
                pg_stat_get_mod_since_analyze(c.oid) AS modifications_since_analyze,
                (
                  #{format(EFFECTIVE_SETTING_SQL, name: 'autovacuum_vacuum_threshold')}::real
                  + #{format(EFFECTIVE_SETTING_SQL, name: 'autovacuum_vacuum_scale_factor')}::real
                  * GREATEST(c.reltuples, 0)
                )::real AS uncapped_vacuum_threshold,
                #{format(EFFECTIVE_SETTING_SQL, name: 'autovacuum_vacuum_max_threshold')}::real
                  AS vacuum_max_threshold,
                (
                  #{format(EFFECTIVE_SETTING_SQL, name: 'autovacuum_analyze_threshold')}::real
                  + #{format(EFFECTIVE_SETTING_SQL, name: 'autovacuum_analyze_scale_factor')}::real
                  * GREATEST(c.reltuples, 0)
                )::real AS analyze_threshold,
                #{format(STORAGE_PARAMETER_SQL, name: 'autovacuum_enabled')}::boolean AS autovacuum_enabled
              FROM pg_class c
              JOIN pg_namespace n ON n.oid = c.relnamespace
              WHERE c.relkind = 'r'
                AND #{PlannerStatistics::GITLAB_SCHEMAS_SQL}
                AND pg_stat_get_dead_tuples(c.oid) > %<min_dead_tuples>d
            ),
            thresholds AS (
              -- PostgreSQL 18 caps the vacuum threshold; a negative cap, or none before 18, leaves it as is
              SELECT backlog.*,
                CASE
                  WHEN vacuum_max_threshold >= 0 AND uncapped_vacuum_threshold > vacuum_max_threshold
                    THEN vacuum_max_threshold
                  ELSE uncapped_vacuum_threshold
                END AS vacuum_threshold
              FROM backlog
            ),
            ranked AS (
              -- the counts cover every table that is reported, not only the ones the limit keeps
              SELECT thresholds.*,
                dead_tuples / NULLIF(vacuum_threshold, 0) AS vacuum_urgency,
                count(*) OVER () AS tables_count,
                count(*) FILTER (WHERE dead_tuples::real > #{OVERDUE_URGENCY} * vacuum_threshold) OVER ()
                  AS overdue_count
              FROM thresholds
              WHERE dead_tuples::real > vacuum_threshold
              ORDER BY vacuum_urgency DESC NULLS FIRST, dead_tuples DESC, oid
              LIMIT %<limit>d
            )
            SELECT schema_name,
              table_name,
              reltuples,
              pg_stat_get_live_tuples(oid) AS live_tuples,
              dead_tuples,
              vacuum_threshold,
              vacuum_urgency,
              modifications_since_analyze,
              analyze_threshold,
              modifications_since_analyze / NULLIF(analyze_threshold, 0) AS analyze_urgency,
              modifications_since_analyze::real > analyze_threshold AS analyze_due,
              autovacuum_enabled,
              pg_stat_get_last_vacuum_time(oid) AS last_vacuum,
              pg_stat_get_last_autovacuum_time(oid) AS last_autovacuum,
              EXTRACT(EPOCH FROM (
                clock_timestamp() - GREATEST(pg_stat_get_last_vacuum_time(oid), pg_stat_get_last_autovacuum_time(oid))
              ))::bigint AS vacuum_age_seconds,
              pg_stat_get_vacuum_count(oid) AS vacuum_count,
              pg_stat_get_autovacuum_count(oid) AS autovacuum_count,
              pg_stat_get_last_analyze_time(oid) AS last_analyze,
              pg_stat_get_last_autoanalyze_time(oid) AS last_autoanalyze,
              pg_stat_get_analyze_count(oid) AS analyze_count,
              pg_stat_get_autoanalyze_count(oid) AS autoanalyze_count,
              tables_count,
              overdue_count
            FROM ranked
            ORDER BY vacuum_urgency DESC NULLS FIRST, dead_tuples DESC, oid
          SQL
          .freeze

          # PostgreSQL 18 takes workers from autovacuum_worker_slots, so a higher
          # autovacuum_max_workers has no effect there.
          MAX_WORKERS_SQL = <<~SQL.squish
            SELECT LEAST(
              current_setting('autovacuum_max_workers')::int,
              COALESCE(current_setting('autovacuum_worker_slots', true), current_setting('autovacuum_max_workers'))::int
            )
          SQL

          # Another session's backend_type is NULL for a role without the privileges of
          # pg_read_all_stats, which would read as no worker running. USAGE, not MEMBER: a member
          # that does not inherit the role (NOINHERIT, or WITH INHERIT FALSE) lacks them too.
          ACTIVITY_READABLE_SQL = <<~SQL.squish
            SELECT current_setting('is_superuser')::boolean
              OR pg_has_role(current_user, 'pg_read_all_stats', 'USAGE')
          SQL

          # Workers are shared by every database on the server, so this is not scoped to one.
          RUNNING_WORKERS_SQL = "SELECT count(*) FROM pg_stat_activity WHERE backend_type = 'autovacuum worker'"

          def execute
            {
              stats_reset: connection.select_value(PlannerStatistics::STATS_RESET_SQL),
              workers: { running: running_workers, max: connection.select_value(MAX_WORKERS_SQL).to_i },
              tables: rows.map { |row| table(row) },
              tables_count: rows.first ? rows.first['tables_count'].to_i : 0,
              min_dead_tuples: MIN_DEAD_TUPLES
            }.merge(verdict([overdue_finding].compact))
          end

          private

          def rows
            @rows ||= connection.select_all(
              format(BACKLOG_SQL, limit: TABLES_LIMIT, min_dead_tuples: MIN_DEAD_TUPLES)
            ).to_a
          end

          # @note Returns nil when the role cannot see other sessions. SELECT on pg_stat_activity can
          #   be revoked outright, as on GitLab.com, even for a role that passes the privilege test.
          def running_workers
            return unless ActiveModel::Type::Boolean.new.cast(connection.select_value(ACTIVITY_READABLE_SQL))

            connection.select_value(RUNNING_WORKERS_SQL).to_i
          rescue ActiveRecord::StatementInvalid => e
            raise unless e.cause.is_a?(PG::InsufficientPrivilege)

            nil
          end

          def table(row)
            {
              schema_name: row['schema_name'],
              table_name: row['table_name'],
              estimated_rows: estimated_rows(row),
              live_tuples: row['live_tuples'].to_i,
              dead_tuples: row['dead_tuples'].to_i,
              autovacuum_enabled: row['autovacuum_enabled'] != false
            }.merge(vacuum_columns(row), analyze_columns(row))
          end

          def vacuum_columns(row)
            {
              vacuum_threshold: row['vacuum_threshold'].to_f.floor,
              vacuum_urgency: urgency(row['vacuum_urgency']),
              last_vacuum: row['last_vacuum'],
              last_autovacuum: row['last_autovacuum'],
              vacuum_age_seconds: row['vacuum_age_seconds']&.to_i,
              vacuum_count: row['vacuum_count'].to_i,
              autovacuum_count: row['autovacuum_count'].to_i
            }
          end

          def analyze_columns(row)
            {
              modifications_since_analyze: row['modifications_since_analyze'].to_i,
              analyze_threshold: row['analyze_threshold'].to_f.floor,
              analyze_urgency: urgency(row['analyze_urgency']),
              analyze_due: row['analyze_due'],
              last_analyze: row['last_analyze'],
              last_autoanalyze: row['last_autoanalyze'],
              analyze_count: row['analyze_count'].to_i,
              autoanalyze_count: row['autoanalyze_count'].to_i
            }
          end

          # @note Returns nil for a table that was never vacuumed or analyzed: its row count is unknown.
          def estimated_rows(row)
            reltuples = row['reltuples'].to_f

            reltuples < 0 ? nil : reltuples.to_i
          end

          # @note Rounded down, so a report never shows a share of the threshold that the count has
          #   not reached. The ratio is nil when the threshold is 0. Whether a table is due comes
          #   from the query's own comparison of the count with the threshold, not from this ratio.
          def urgency(ratio)
            ratio&.to_d&.floor(2)&.to_f
          end

          def overdue_finding
            count = rows.first ? rows.first['overdue_count'].to_i : 0
            return if count == 0

            {
              severity: Findings::WARNING,
              code: 'autovacuum_backlog_overdue',
              message: format(ns_(
                'DatabaseDiagnostics|%{count} table has more than %{multiple} times the dead tuples that ' \
                  'trigger autovacuum and more than %{minimum} dead tuples. This is expected for a short ' \
                  'time after a bulk delete or update. Otherwise autovacuum is not keeping up with it: ' \
                  'every autovacuum worker is busy, a long-running transaction or a replication slot holds ' \
                  'back cleanup, or autovacuum is disabled for the table.',
                'DatabaseDiagnostics|%{count} tables have more than %{multiple} times the dead tuples that ' \
                  'trigger autovacuum and more than %{minimum} dead tuples each. This is expected for a ' \
                  'short time after a bulk delete or update. Otherwise autovacuum is not keeping up with ' \
                  'them: every autovacuum worker is busy, a long-running transaction or a replication slot ' \
                  'holds back cleanup, or autovacuum is disabled for the tables.',
                count), count: count, multiple: OVERDUE_URGENCY,
                minimum: ActiveSupport::NumberHelper.number_to_delimited(MIN_DEAD_TUPLES))
            }
          end
        end
      end
    end
  end
end
