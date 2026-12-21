# frozen_string_literal: true

module Gitlab
  module Database
    module Migrations
      REGULAR_PATH_REGEX = %r{db/(\w+/)?migrate}
      POST_DEPLOYMENT_PATH_REGEX = %r{db/(\w+/)?post_migrate}

      def self.post_deployment?(path)
        path.to_s.match?(POST_DEPLOYMENT_PATH_REGEX)
      end
    end
  end
end
