# frozen_string_literal: true

module ClickHouse # rubocop:disable Gitlab/BoundedContexts -- existing module
  module MigrationSupport
    class ListPendingMigrationsService < BaseMigrationService
      def execute
        # Listing must not create the table, and no migration has run without it.
        executed_versions = schema_migration.table_exists? ? schema_migration.all_versions.to_set : Set.new

        pending_migrations = migrations
          .reject { |migration| executed_versions.include?(migration.version.to_s) }
          .map { |migration| migration_to_hash(migration) }

        ServiceResponse.success(payload: { migrations: pending_migrations })
      end

      private

      def migration_to_hash(migration)
        {
          version: migration.version,
          name: migration.name,
          filename: migration.basename
        }
      end
    end
  end
end
