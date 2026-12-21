# frozen_string_literal: true

module API
  module Entities
    class Member < Grape::Entity
      expose :user, merge: true, using: ::API::Entities::UserBasic
      expose :access_level, documentation: { type: 'String' }
      expose :created_at, documentation: { type: 'DateTime' }
      expose :created_by, using: ::API::Entities::UserBasic, expose_nil: false,
        if: ->(member) { member.is_source_accessible_to_current_user }
      expose :expires_at, documentation: { type: 'Date' }
      expose :two_factor_enabled,
        documentation: {
          type: 'Boolean',
          desc: 'If `true`, the user has two-factor authentication enabled. ' \
            'Returned only for users with the Owner role and administrators. ' \
            '[Introduced](https://gitlab.com/gitlab-org/gitlab/-/issues/385177) in GitLab 19.4.'
        },
        if: ->(member, opts) {
          member.user && Ability.allowed?(opts[:current_user], :read_two_factor_member,
            opts[:source] || member.source)
        } do |member, _opts|
          member.user.two_factor_enabled?
        end
    end
  end
end

API::Entities::Member.prepend_mod_with('API::Entities::Member', with_descendants: true)
