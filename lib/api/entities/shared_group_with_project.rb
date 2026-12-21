# frozen_string_literal: true

module API
  module Entities
    class SharedGroupWithProject < Grape::Entity
      expose :group_id, documentation: { type: 'Integer', format: 'int64' }
      expose :group_name, documentation: { type: 'String' } do |group_link, _options|
        group_link.group.name
      end
      expose :group_full_path, documentation: { type: 'String' } do |group_link, _options|
        group_link.group.full_path
      end
      expose :group_access, as: :group_access_level, documentation: { type: 'String' }
      expose :expires_at, documentation: { type: 'Date' }
    end
  end
end
