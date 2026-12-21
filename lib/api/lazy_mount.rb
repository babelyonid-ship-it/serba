# frozen_string_literal: true

module API
  # Rack app mounted in place of API::API in development. Routes are drawn again after every
  # code reload, and mounting API::API there loads the whole REST API each time. This loads
  # it on the first API request instead. Set GITLAB_LAZY_API_MOUNT=false to mount API::API
  # in development too, as the other environments do.
  module LazyMount
    class << self
      def target
        lazy = Rails.env.development? && Gitlab::Utils.to_boolean(ENV['GITLAB_LAZY_API_MOUNT'], default: true)

        lazy ? self : app
      end

      def call(env)
        app.call(env)
      end

      # @note Sets the logger on every call: Grape replaces it with a copy each time an API class is defined.
      def app
        ::API::API.tap { |api| api.logger Rails.logger }
      end
    end
  end
end
