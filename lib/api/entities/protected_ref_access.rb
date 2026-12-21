# frozen_string_literal: true

module API
  module Entities
    class ProtectedRefAccess < Grape::Entity
      expose :id,
        documentation: { type: 'Integer', format: 'int64', example: 1, desc: 'ID of the access level configuration.' }
      # rubocop:disable API/AccessLevelStringType -- Introduced before the cop
      expose :access_level,
        documentation: { type: 'Integer', example: 40, desc: 'Access level the configuration grants.' }
      # rubocop:enable API/AccessLevelStringType
      expose :humanize, as: :access_level_description,
        documentation: { type: 'String', example: 'Maintainers',
                         desc: 'Human-readable description of the access level. ' \
                           'The name of a group or deploy key you cannot view is ' \
                           'replaced by a generic label.' } do |access|
        access.humanize(options[:current_user])
      end
      expose :deploy_key_id,
        documentation: { type: 'Integer', format: 'int64', nullable: true, example: 1,
                         desc: 'ID of the deploy key with access, or null if you cannot view the deploy key.' },
        if: ->(access) { access.has_attribute?(:deploy_key_id) } do |access|
        access.deploy_key_id unless hidden_deploy_key?
      end

      private

      def hidden_deploy_key?
        object.deploy_key_id.present? && !Ability.allowed?(options[:current_user], :read_deploy_key, object.deploy_key)
      end
    end
  end
end

API::Entities::ProtectedRefAccess.prepend_mod_with('API::Entities::ProtectedRefAccess')
