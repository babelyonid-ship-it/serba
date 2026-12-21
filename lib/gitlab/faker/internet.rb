# frozen_string_literal: true

module Gitlab
  module Faker
    module Internet
      extend self

      MAX_TRIES = 10

      def unique_username
        MAX_TRIES.times do
          username = ::FFaker::Internet.unique.user_name
          return username unless reserved?(username)
        end

        raise FFaker::UniqueUtils::RetryLimitExceeded, "Retry limit exceeded for unique_username"
      end

      private

      def reserved?(username)
        User.ends_with_reserved_file_extension?(username) ||
          Users::ReservedAiUsernameValidator::PREFIXES.any? { |prefix| username.downcase.start_with?(prefix) }
      end
    end
  end
end
