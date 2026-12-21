# frozen_string_literal: true

module ClickHouse # rubocop:disable Gitlab/BoundedContexts -- existing module
  module MigrationSupport
    # Records a ClickHouse migration as executed without running it, so that `gitlab:clickhouse:migrate`
    # skips it.
    class MarkMigrationService < BaseMigrationService
      include Gitlab::ExclusiveLeaseHelpers

      VERSION_FORMAT = /\A[1-9]\d*\z/
      LEASE_TTL = 1.minute

      def initialize(database:, version:)
        super(database: database)
        @version = version.to_s
      end

      def execute
        unless VERSION_FORMAT.match?(version)
          return error('Must give a version argument that is a non-zero integer', :invalid_version)
        end

        unless migrations.any? { |migration| migration.version.to_s == version }
          return error("No ClickHouse migration with version '#{version}' exists for the #{database} database",
            :not_found)
        end

        # The migrator holds this lease for a whole `migrate` run, which could still run this migration.
        in_lock(ExclusiveLock::MIGRATION_LEASE_KEY, ttl: LEASE_TTL, retries: 0) do
          mark_migration
        end
      rescue Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError
        error("A ClickHouse migration is running on database #{database}. Try again after it finishes",
          :migration_running)
      end

      private

      attr_reader :version

      def mark_migration
        schema_migration.ensure_table

        if schema_migration.all_versions.include?(version)
          return error("Migration version '#{version}' is already marked complete on ClickHouse database #{database}",
            :already_marked)
        end

        schema_migration.create!(version: version)

        ServiceResponse.success(
          message: "Successfully marked '#{version}' as complete on ClickHouse database #{database}"
        )
      end

      def error(message, reason)
        ServiceResponse.error(message: message, reason: reason)
      end
    end
  end
end
