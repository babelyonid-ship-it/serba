# frozen_string_literal: true

module ClickHouse # rubocop:disable Gitlab/BoundedContexts -- existing module
  module MigrationSupport
    class BaseMigrationService
      def initialize(database:)
        @database = database.to_sym
      end

      private

      attr_reader :database

      # @note Includes post-deployment migrations whatever `SKIP_POST_DEPLOYMENT_MIGRATIONS` says,
      #   because skipping a failed post-deployment migration is the main use case.
      def migrations
        MigrationContext.new(connection, migrations_paths, schema_migration).migrations
      end

      def migrations_paths
        paths = Migrator.migrations_paths(database, include_post_deployment: true)

        # The paths are relative, and a web server's working directory need not be the Rails root.
        Array(paths).map { |path| Rails.root.join(path).to_s }
      end

      def schema_migration
        @schema_migration ||= SchemaMigration.new(connection)
      end

      def connection
        @connection ||= ::ClickHouse::Connection.new(database)
      end
    end
  end
end
