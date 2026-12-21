# frozen_string_literal: true

module ClickHouse # rubocop:disable Gitlab/BoundedContexts -- existing module
  module MigrationSupport
    module API
      module Entities
        class Migration < Grape::Entity
          expose :version, documentation: {
            type: 'Integer', example: 20261203102740, desc: 'Version of the migration.'
          }
          expose :name, documentation: {
            type: 'String', example: 'RebuildAgentPlatformSessionsWithTraversalPathV2',
            desc: 'Class name of the migration.'
          }
          expose :filename, documentation: {
            type: 'String', example: '20261203102740_rebuild_agent_platform_sessions_with_traversal_path_v2.rb',
            desc: 'Filename of the migration.'
          }
        end
      end
    end
  end
end
