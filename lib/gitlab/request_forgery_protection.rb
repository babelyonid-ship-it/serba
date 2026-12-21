# frozen_string_literal: true

# A module to check CSRF tokens in requests.
# It's used in API helpers and OmniAuth.
# Usage: GitLab::RequestForgeryProtection.call(env)

module Gitlab
  module RequestForgeryProtection
    SAFE_REQUEST_METHODS = %w[GET HEAD].freeze

    class Controller < BaseActionController
      protect_from_forgery with: :exception, prepend: true

      def initialize
        super

        # Squelch noisy and unnecessary "Can't verify CSRF token authenticity." messages.
        # X-Csrf-Token is only one authentication mechanism for API helpers.
        self.logger = ActiveSupport::Logger.new(File::NULL)
      end

      def index
        head :ok
      end
    end

    def self.app
      @app ||= Controller.action(:index)
    end

    def self.call(env)
      app.call(env)
    end

    # @note Pass the request's own env, not a copy. Rack 3 reads the body only once and
    #   caches the parsed form in env, so parsing a copy leaves the body empty for later readers.
    #   To verify as another method, such as POST, pass request_method instead of changing env.
    def self.verified?(env, request_method: env['REQUEST_METHOD'])
      # ActionController's verified_request? is unconditionally true for GET and HEAD, so
      # returning early skips a controller dispatch on every request without a token.
      return true if SAFE_REQUEST_METHODS.include?(request_method)

      minimal_env = env.slice('rack.session', 'HTTP_X_CSRF_TOKEN')
                      .merge('REQUEST_METHOD' => request_method, 'rack.input' => StringIO.new(''))

      # The CSRF token for some requests is in the form instead of headers.
      # This line of code is used to accommodate this situation. See: https://gitlab.com/gitlab-org/gitlab/-/issues/443398
      minimal_env['HTTP_X_CSRF_TOKEN'] ||= authenticity_token_from_form(env)

      call(minimal_env)

      true
    rescue ActionController::InvalidAuthenticityToken
      false
    end

    # @note Rack 3 leaves the input at EOF, so rewind it for apps that read the raw body.
    def self.authenticity_token_from_form(env)
      Rack::Request.new(env).params['authenticity_token']
    ensure
      input = env[Rack::RACK_INPUT]
      input.rewind if input.respond_to?(:rewind)
    end
    private_class_method :authenticity_token_from_form
  end
end
