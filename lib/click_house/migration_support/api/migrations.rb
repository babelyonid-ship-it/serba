# frozen_string_literal: true

module ClickHouse # rubocop:disable Gitlab/BoundedContexts -- existing module
  module MigrationSupport
    module API
      class Migrations < ::API::Base
        feature_category :database
        urgency :low

        MARK_ERROR_STATUSES = {
          invalid_version: 400,
          not_found: 404,
          migration_running: 409,
          already_marked: 422
        }.freeze

        before do
          authenticated_as_admin!
        end

        helpers do
          def click_house_database
            database = params[:database]

            unless ::ClickHouse::Client.database_configured?(database.to_sym)
              render_api_error!("ClickHouse database '#{database}' is not configured", 404)
            end

            database
          end
        end

        namespace 'admin/clickhouse/migrations' do
          desc 'List pending ClickHouse migrations' do
            detail 'Lists the ClickHouse migrations, including post-deployment migrations, that are not recorded ' \
              'as executed.'
            success Entities::PendingMigrations
            failure [
              { code: 401, message: '401 Unauthorized' },
              { code: 403, message: '403 Forbidden' },
              { code: 404, message: 'ClickHouse database is not configured' }
            ]
            tags %w[migrations]
          end
          params do
            optional :database,
              type: String,
              values: ::Gitlab::ClickHouse::DATABASES.map(&:to_s),
              default: 'main',
              desc: 'ClickHouse database to query.'
          end
          route_setting :authorization, permissions: :read_database_migration, boundary_type: :instance,
            assignable_when: [:admin]
          get 'pending' do
            database = click_house_database
            migrations = ListPendingMigrationsService.new(database: database).execute.payload[:migrations]

            present(
              { pending_migrations: migrations, database: database, total_pending: migrations.size },
              with: Entities::PendingMigrations
            )
          end

          desc 'Mark a ClickHouse migration as successful' do
            detail 'Records a pending ClickHouse migration as executed without running it, so that ' \
              '`gitlab:clickhouse:migrate` skips it. Use this endpoint to skip a failing migration after you ' \
              'determine it is safe to skip. Returns `409` while a ClickHouse migration is running.'
            success [
              { code: 201, message: '201 Created' }
            ]
            failure [
              { code: 400, message: 'Bad request: invalid `timestamp` or `database`' },
              { code: 401, message: '401 Unauthorized' },
              { code: 403, message: '403 Forbidden' },
              { code: 404, message: 'ClickHouse database is not configured, or no migration has the version' },
              { code: 409, message: 'A ClickHouse migration is running' },
              { code: 422, message: 'Migration is already marked complete' }
            ]
            tags %w[migrations]
          end
          params do
            requires :timestamp, type: Integer, values: 1.., desc: 'Version timestamp of the migration.'
            optional :database,
              type: String,
              values: ::Gitlab::ClickHouse::DATABASES.map(&:to_s),
              default: 'main',
              desc: 'ClickHouse database for which the migration is skipped.'
          end
          route_setting :authorization, permissions: :mark_database_migration, boundary_type: :instance,
            assignable_when: [:admin]
          post ':timestamp/mark' do
            response = MarkMigrationService.new(
              database: click_house_database,
              version: params[:timestamp]
            ).execute

            if response.success?
              created!
            else
              render_api_error!(response.message, MARK_ERROR_STATUSES.fetch(response.reason))
            end
          end
        end
      end
    end
  end
end
