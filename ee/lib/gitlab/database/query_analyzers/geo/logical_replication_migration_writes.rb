# frozen_string_literal: true

module Gitlab
  module Database
    module QueryAnalyzers
      module Geo
        # Tables in the schemas RestrictAllowedSchemas exempts (mapped to nil) may be written by both
        # data migrations (DML mode, `restrict_gitlab_migration`) and schema migrations (DDL mode). A
        # Geo logical replication subscriber skips data migrations, whose rows arrive by replication,
        # but runs schema migrations. So a per-site table (not replicated) written by a data migration
        # never gets that write on the subscriber, and a replicated table written by a schema migration
        # gets it twice: once locally and once from the publisher.
        class LogicalReplicationMigrationWrites < Base
          PerSiteTableWrittenInDataMigrationError = Class.new(QueryAnalyzerError)
          ReplicatedTableWrittenInSchemaMigrationError = Class.new(QueryAnalyzerError)

          # Data migrations that finalize a batched background migration inline write transition logs.
          # The subscriber missing them is harmless: they are per-site diagnostic history.
          PER_SITE_WRITES_ALLOWED_IN_DATA_MIGRATIONS = %w[batched_background_migration_job_transition_logs].freeze

          # Migration version => why it is safe on a subscriber. Do not add new entries: fix the
          # migration instead.
          ALLOWED_VIOLATIONS = {
            20260509012718 => 'Schema migration that deletes loose_foreign_keys_deleted_records rows. Harmless ' \
              'on an LR subscriber: it runs there after catching up with the publisher (see the upgrade ' \
              'steps in Tasks::Gitlab::Geo::LogicalReplication), and a replicated DELETE of a row that is ' \
              'already gone is skipped. Remove at the next squash.'
          }.freeze

          # rubocop:disable Gitlab/DocumentationLinks/HardcodedUrl -- developer docs for migration authors, not users
          DOCUMENTATION_URL =
            'https://docs.gitlab.com/development/database/migrations_for_multiple_databases/#geo-logical-replication'
          # rubocop:enable Gitlab/DocumentationLinks/HardcodedUrl

          class << self
            def enabled?
              # Outside development and test, QueryAnalyzer reports a violation to error tracking
              # instead of raising it, so it never fails an upgrade.
              true
            end

            def analyze(parsed)
              return unless parsed.pg
              # The migration mode lives in RestrictAllowedSchemas' context; without it the mode is unknown
              return unless RestrictAllowedSchemas.context

              tables = written_tables(parsed)

              if RestrictAllowedSchemas.dml_mode?
                violations = tables & (per_site_tables - PER_SITE_WRITES_ALLOWED_IN_DATA_MIGRATIONS)
                raise_per_site_table_error(violations, parsed) if violations.any?
              else
                violations = tables & replicated_exempt_tables
                raise_replicated_table_error(violations, parsed) if violations.any?
              end
            end

            def per_site_tables
              @per_site_tables ||= ::Gitlab::Geo::LogicalReplication::EXCLUDED_TABLES.to_set.freeze
            end

            def replicated_exempt_tables
              @replicated_exempt_tables ||= begin
                exempt_schemas = RestrictAllowedSchemas::SCHEMA_MAPPING.select { |_, mapped| mapped.nil? }.keys

                ::Gitlab::Database::GitlabSchema.tables_to_schema
                  .filter_map { |table, schema| table if exempt_schemas.include?(schema) }
                  .to_set
                  .subtract(per_site_tables)
                  .freeze
              end
            end

            def allowed_violation?(version)
              ALLOWED_VIOLATIONS.key?(version.to_i)
            end

            private

            def written_tables(parsed)
              # Resolve partitions to their root with the rule GitlabSchema.find_table_schema uses:
              # strip the schema, then a numeric suffix (`loose_foreign_keys_deleted_records_1`,
              # `batched_background_migration_job_transition_logs_202601`).
              (parsed.pg.dml_tables + truncated_tables(parsed))
                .to_set { |name| name.split('.').last.sub(/_\d+\z/, '') }
            end

            def truncated_tables(parsed)
              # PgQuery lists TRUNCATE targets as DDL tables, but TRUNCATE deletes rows like a DML write.
              parsed.pg.tree.stmts.flat_map do |raw|
                raw.stmt.truncate_stmt&.relations.to_a.map { |node| node.range_var.relname }
              end
            end

            def raise_per_site_table_error(tables, parsed)
              raise PerSiteTableWrittenInDataMigrationError,
                "Data migration (restrict_gitlab_migration) writes per-site table(s) #{tables.to_a} " \
                  "with '#{parsed.sql}'. These tables are not replicated to a Geo logical replication " \
                  "subscriber, which skips data migrations, so the write never happens there. " \
                  "Move the write to a schema migration (without restrict_gitlab_migration). " \
                  "For more information visit: #{DOCUMENTATION_URL}"
            end

            def raise_replicated_table_error(tables, parsed)
              raise ReplicatedTableWrittenInSchemaMigrationError,
                "Schema migration writes replicated table(s) #{tables.to_a} with '#{parsed.sql}'. " \
                  "A Geo logical replication subscriber runs schema migrations and also receives the " \
                  "publisher's rows for these tables, so the write collides with or diverges from " \
                  "the replicated rows. " \
                  "Move the write to a data migration with restrict_gitlab_migration: the schema of " \
                  "the data it belongs to, or the table's own schema (for example " \
                  "gitlab_shared_cell_local) to write it on every database. Data migrations cannot " \
                  "run DDL, so use DELETE instead of TRUNCATE. " \
                  "For more information visit: #{DOCUMENTATION_URL}"
            end
          end
        end
      end
    end
  end
end
