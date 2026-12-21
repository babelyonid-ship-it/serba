# frozen_string_literal: true

module API
  module Entities
    class Invitation < Grape::Entity
      expose :access_level, documentation: { type: 'String' }
      expose :created_at, documentation: { type: 'DateTime' }
      expose :expires_at, documentation: { type: 'Date' }
      expose :invite_email, documentation: { type: 'String' }
      expose :invite_token, documentation: { type: 'String' }
      expose :user_name, documentation: { type: 'String' }, if: ->(member, _) { member.user.present? }
      expose :created_by_name, documentation: { type: 'String' }
    end
  end
end
