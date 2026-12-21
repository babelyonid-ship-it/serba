# frozen_string_literal: true

module API
  module Entities
    module ProtectedEnvironments
      class DeployAccessLevel < Grape::Entity
        expose :id,
          documentation: { type: 'Integer', format: 'int64', example: 1, desc: 'ID of the access level configuration.' }
        # rubocop:disable API/AccessLevelStringType -- Introduced before the cop
        expose :access_level,
          documentation: { type: 'Integer', example: 40, desc: 'Access level the configuration grants.' }
        # rubocop:enable API/AccessLevelStringType
        expose :humanize, as: :access_level_description,
          documentation: { type: 'String', example: 'Maintainers',
                           desc: 'Human-readable description of the access level.' }
        expose :user_id,
          documentation: { type: 'Integer', format: 'int64', example: 1,
                           desc: 'ID of the user with access. Premium and Ultimate only.' }
        expose :group_id,
          documentation: { type: 'Integer', format: 'int64', example: 1,
                           desc: 'ID of the group with access. Premium and Ultimate only.' }
        expose :group_inheritance_type, documentation: { type: 'Integer', example: 0 }
      end
    end
  end
end
