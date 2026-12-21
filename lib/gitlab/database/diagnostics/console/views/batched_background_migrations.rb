# frozen_string_literal: true

module Gitlab
  module Database
    module Diagnostics
      module Console
        module Views
          class BatchedBackgroundMigrations < Base
            MIGRATION_HEADERS = ['ID', 'JOB CLASS', 'TABLE', 'COLUMN', 'STATUS'].freeze
            CAPPED = "Only the first #{Checks::BatchedBackgroundMigrations::MIGRATIONS_LIMIT} migrations " \
              'are listed. The findings count every migration.'.freeze

            def self.title
              'Batched background migrations'
            end

            private

            def print_database(database_name, payload)
              batched_background_migrations = payload[:batched_background_migrations] || {}

              print_status(database_name, batched_background_migrations)
              print_findings(batched_background_migrations[:findings] || [])
              print_migrations(
                database_name, batched_background_migrations[:migrations] || [],
                batched_background_migrations[:migrations_capped]
              )
            end

            def print_migrations(database_name, migrations, capped)
              return if migrations.empty?

              printer.table(MIGRATION_HEADERS, migrations.map { |migration| migration_row(database_name, migration) })
              printer.detail(CAPPED) if capped
            end

            def migration_row(database_name, migration)
              [
                "#{database_name}_#{migration[:id]}", migration[:job_class_name], migration[:table_name],
                migration[:column_name], migration[:status]
              ]
            end
          end
        end
      end
    end
  end
end
