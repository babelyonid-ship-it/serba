# frozen_string_literal: true

module Gitlab
  module Database
    module Diagnostics
      module Checks
        class BatchedBackgroundMigrations < Base
          MIGRATIONS_LIMIT = 50

          TABLE_NAME = 'batched_background_migrations'

          # Hard-coded so this file loads without Rails, as the console views do. The spec compares
          # these with the BatchedMigration state machine.
          FAILED = 4
          UNFINISHED = [0, 1, 5].freeze
          STATUS_NAMES = {
            0 => 'paused',
            1 => 'active',
            4 => 'failed',
            5 => 'finalizing'
          }.freeze

          REPORTED_STATUSES_SQL = ([FAILED] + UNFINISHED).sort.join(', ').freeze

          COUNTS_SQL = <<~SQL.freeze
            SELECT status, count(*) AS count
            FROM #{TABLE_NAME}
            WHERE status IN (#{REPORTED_STATUSES_SQL})
            %<schema_filter>s
            GROUP BY status
          SQL

          # Failed rows first, so the limit never cuts a failed row before an unfinished one.
          MIGRATIONS_SQL = <<~SQL.freeze
            SELECT id, job_class_name, table_name, column_name, status
            FROM #{TABLE_NAME}
            WHERE status IN (#{REPORTED_STATUSES_SQL})
            %<schema_filter>s
            ORDER BY (status = #{FAILED}) DESC, id
            LIMIT %<limit>d
          SQL

          def execute
            return empty_result(nil) unless table_expected?
            return empty_result(not_checked_finding) unless connection.table_exists?(TABLE_NAME)

            counts = status_counts
            failed = counts.fetch(FAILED, 0)
            unfinished = counts.values_at(*UNFINISHED).compact.sum

            {
              migrations: migrations,
              migrations_capped: failed + unfinished > MIGRATIONS_LIMIT
            }.merge(verdict([failed_finding(failed), unfinished_finding(unfinished)].compact))
          end

          private

          def empty_result(finding)
            { migrations: [], migrations_capped: false }.merge(verdict([finding].compact))
          end

          def table_expected?
            # Geo and embedding never hold the table.
            schemas.nil? || schemas.include?(Gitlab::Database::GitlabSchema.table_schema!(TABLE_NAME).to_sym)
          end

          def schemas
            Gitlab::Database.gitlab_schemas_for_connection(connection)
          end

          def schema_filter
            return '' if schemas.nil?

            # A database decomposed by physical copy keeps the rows of the other database.
            "AND gitlab_schema IN (#{quoted_names(schemas.map(&:to_s))})"
          end

          def status_counts
            sql = format(COUNTS_SQL, schema_filter: schema_filter)

            connection.select_all(sql).to_h { |row| [row['status'].to_i, row['count'].to_i] }
          end

          def migrations
            sql = format(MIGRATIONS_SQL, schema_filter: schema_filter, limit: MIGRATIONS_LIMIT)

            connection.select_all(sql).map do |row|
              {
                id: row['id'].to_i,
                job_class_name: row['job_class_name'],
                table_name: row['table_name'],
                column_name: row['column_name'],
                status: STATUS_NAMES.fetch(row['status'].to_i)
              }
            end
          end

          def failed_finding(count)
            return if count == 0

            {
              severity: Findings::ERROR,
              code: 'batched_background_migrations_failed',
              message: format(ns_(
                'DatabaseDiagnostics|%{count} batched background migration failed. A later upgrade that ' \
                  'finalizes it fails. See the failed migration on the background migrations page of the ' \
                  'Admin area, and fix it before the next upgrade.',
                'DatabaseDiagnostics|%{count} batched background migrations failed. A later upgrade that ' \
                  'finalizes them fails. See the failed migrations on the background migrations page of the ' \
                  'Admin area, and fix them before the next upgrade.',
                count), count: count)
            }
          end

          def unfinished_finding(count)
            return if count == 0

            {
              severity: Findings::WARNING,
              code: 'batched_background_migrations_unfinished',
              message: format(ns_(
                'DatabaseDiagnostics|%{count} batched background migration is not finished. Wait for it ' \
                  'to finish. If it is paused, resume it on the background migrations page of the Admin ' \
                  'area. If it is finalizing and no upgrade is running, run it again with the ' \
                  'gitlab:background_migrations:execute Rake task, using its database and ID. Do this ' \
                  'before the next upgrade.',
                'DatabaseDiagnostics|%{count} batched background migrations are not finished. Wait for them ' \
                  'to finish. If they are paused, resume them on the background migrations page of the Admin ' \
                  'area. If they are finalizing and no upgrade is running, run them again with the ' \
                  'gitlab:background_migrations:execute Rake task, using their database and IDs. Do this ' \
                  'before the next upgrade.',
                count), count: count)
            }
          end

          def not_checked_finding
            {
              severity: Findings::WARNING,
              code: 'batched_background_migrations_not_checked',
              message: s_('DatabaseDiagnostics|Batched background migrations were not checked, because the ' \
                'batched_background_migrations table does not exist on this database.')
            }
          end
        end
      end
    end
  end
end
