# frozen_string_literal: true

module API
  module Entities
    module Users
      # `local_time_iso8601` is feature-bounded to `GET /users/:id`, so it is exposed on the
      # profile entities instead of the widely reused `API::Entities::User`.
      module LocalTimeIso8601
        extend ActiveSupport::Concern

        included do
          include TimeZoneHelper

          expose :local_time_iso8601,
            documentation: {
              type: 'String',
              nullable: true,
              desc: "The user's local time in ISO 8601 format, without a time zone offset. " \
                'For example, `2021-07-20T15:30:00`. The value is `null` if the user has no time zone set.'
            } do |user|
            local_time_iso8601(user.timezone)
          end
        end
      end
    end
  end
end
