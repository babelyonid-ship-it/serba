# frozen_string_literal: true

module API
  module Entities
    class SharedGroupWithGroup < Grape::Entity
      expose :shared_with_group_id, as: :group_id, documentation: { type: 'Integer', format: 'int64' }
      expose :group_name, documentation: { type: 'String' } do |group_link|
        group_link.shared_with_group.name
      end
      expose :group_full_path, documentation: { type: 'String' } do |group_link|
        group_link.shared_with_group.full_path
      end
      expose :group_access, as: :group_access_level, documentation: { type: 'String' }
      expose :expires_at, documentation: { type: 'Date' }
    end
  end
end

API::Entities::SharedGroupWithGroup.prepend_mod_with('API::Entities::SharedGroupWithGroup')
