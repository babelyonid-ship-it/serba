# frozen_string_literal: true

module Gitlab
  module Database
    module Diagnostics
      module Checks
        class UnvalidatedConstraints < Base
          include Gitlab::Utils::StrongMemoize

          PROBE_TIMEOUT = 15 # seconds, for one constraint
          TOTAL_BUDGET = 120 # seconds, for one database
          CONSTRAINTS_LIMIT = 50

          VIOLATED = 'violated'
          NOT_CHECKED = 'not_checked'
          STATUS_ORDER = { VIOLATED => 0, NOT_CHECKED => 1 }.freeze

          # coninhcount = 0 lists a partitioned table once, under its parent. Smallest tables first:
          # a parent has no pages, and pg_partition_tree is empty for a regular table.
          CONSTRAINTS_QUERY = <<~SQL
            SELECT n.nspname AS schema_name, c.relname AS table_name,
              quote_ident(n.nspname) || '.' || quote_ident(c.relname) AS quoted_table_name,
              con.conname AS constraint_name,
              pg_get_expr(con.conbin, con.conrelid) AS definition
            FROM pg_constraint con
            JOIN pg_class c ON c.oid = con.conrelid
            JOIN pg_namespace n ON n.oid = c.relnamespace
            WHERE con.contype = 'c' AND NOT con.convalidated AND con.coninhcount = 0
              AND #{PlannerStatistics::GITLAB_SCHEMAS_SQL}
            ORDER BY COALESCE(
                (SELECT sum(p.relpages) FROM pg_partition_tree(c.oid) t JOIN pg_class p ON p.oid = t.relid),
                c.relpages
              ), c.relname, con.conname
          SQL
          .freeze

          # A CHECK fails only when its expression is false, and NOT (NULL) is NULL, as the
          # constraint needs. Do not rewrite this as IS NOT TRUE.
          PROBE_QUERY = 'SELECT 1 FROM %{table} WHERE NOT (%{definition}) LIMIT 1'

          def execute
            rows = connection.select_all(CONSTRAINTS_QUERY).to_a
            results = rows.filter_map { |row| result(row) }
            results.sort_by! do |r|
              [STATUS_ORDER.fetch(r[:status]), r[:schema_name], r[:table_name], r[:constraint_name]]
            end

            {
              constraints: results.first(CONSTRAINTS_LIMIT),
              constraints_capped: results.size > CONSTRAINTS_LIMIT,
              checked_count: rows.size - results.count { |r| r[:status] == NOT_CHECKED }
            }.merge(verdict(findings(results)))
          end

          private

          def result(row)
            status = probe(row)
            return if status == :ok

            {
              schema_name: row['schema_name'],
              table_name: row['table_name'],
              constraint_name: row['constraint_name'],
              definition: row['definition'],
              status: status
            }
          end

          def probe(row)
            limit_ms = [PROBE_TIMEOUT * 1000, remaining_budget_ms].min
            return NOT_CHECKED if limit_ms <= 0

            violated = false

            # Always rolled back: releasing the savepoint would keep SET LOCAL for the
            # rest of the outer transaction.
            connection.transaction(requires_new: true) do # rubocop:disable Performance/ActiveRecordSubtransactions -- rolled back to undo SET LOCAL
              connection.execute(format("SET LOCAL statement_timeout TO '%dms'", limit_ms)) # rubocop:disable Database/AvoidUsingConnectionExecute -- SET LOCAL must run on the transaction's connection
              violated = select_violating_row?(row)

              raise ActiveRecord::Rollback
            end

            violated ? VIOLATED : :ok
          rescue ActiveRecord::QueryCanceled, ActiveRecord::LockWaitTimeout # rubocop:disable Database/RescueQueryCanceled -- the time limit is the point of the probe
            NOT_CHECKED
          rescue ActiveRecord::StatementInvalid => e
            case e.cause
            when PG::InsufficientPrivilege then NOT_CHECKED
            # The expression fails on a row, so VALIDATE CONSTRAINT fails on that row too.
            when PG::DataException then VIOLATED
            else raise
            end
          end

          def select_violating_row?(row)
            sql = format(PROBE_QUERY, table: row['quoted_table_name'], definition: row['definition'])

            # The probe names every table of the database, including those the connection's
            # gitlab_schema analyzers do not allow, such as ones left over from a decomposition.
            Gitlab::Database::QueryAnalyzers::Base.suppress_schema_issues_for_decomposed_tables do
              connection.select_value(sql).present?
            end
          end

          def budget_ends_at
            Gitlab::Metrics::System.monotonic_time + TOTAL_BUDGET
          end
          strong_memoize_attr :budget_ends_at

          def remaining_budget_ms
            ((budget_ends_at - Gitlab::Metrics::System.monotonic_time) * 1000).floor
          end

          def findings(results)
            [
              violated_finding(results.count { |r| r[:status] == VIOLATED }),
              not_checked_finding(results.count { |r| r[:status] == NOT_CHECKED })
            ].compact
          end

          def violated_finding(count)
            return if count == 0

            {
              severity: Findings::WARNING,
              code: 'unvalidated_constraints_violated',
              message: format(ns_(
                'DatabaseDiagnostics|%{count} constraint is not validated and has rows that violate it. ' \
                  'A later upgrade that validates it fails. Correct or remove those rows before the ' \
                  'next upgrade.',
                'DatabaseDiagnostics|%{count} constraints are not validated and have rows that violate ' \
                  'them. A later upgrade that validates them fails. Correct or remove those rows before ' \
                  'the next upgrade.',
                count), count: count)
            }
          end

          def not_checked_finding(count)
            return if count == 0

            {
              severity: Findings::WARNING,
              code: 'unvalidated_constraints_not_checked',
              message: format(ns_(
                'DatabaseDiagnostics|%{count} constraint was not checked, because the check ran out of ' \
                  'time or could not read the table. Its state is unknown, not OK.',
                'DatabaseDiagnostics|%{count} constraints were not checked, because the check ran out ' \
                  'of time or could not read the table. Their state is unknown, not OK.',
                count), count: count)
            }
          end
        end
      end
    end
  end
end
