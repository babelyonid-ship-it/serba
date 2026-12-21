# frozen_string_literal: true

module ClickHouse # rubocop:disable Gitlab/BoundedContexts -- existing module
  module MigrationSupport
    module API
      module Entities
        class PendingMigrations < Grape::Entity
          # rubocop:disable API/EntityFieldType -- the cop accepts only `::API::Entities::` classes for `using:`
          expose :pending_migrations,
            using: ::ClickHouse::MigrationSupport::API::Entities::Migration,
            documentation: {
              type: '::ClickHouse::MigrationSupport::API::Entities::Migration', is_array: true,
              desc: 'Migrations, including post-deployment migrations, that are not recorded as executed, ' \
                'sorted by `version`.'
            }
          # rubocop:enable API/EntityFieldType
          expose :database, documentation: {
            type: 'String', example: 'main', desc: 'Name of the ClickHouse database.'
          }
          expose :total_pending, documentation: { type: 'Integer', example: 1, desc: 'Number of pending migrations.' }
        end
      end
    end
  end
end
