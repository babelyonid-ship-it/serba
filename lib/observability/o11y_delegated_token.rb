# frozen_string_literal: true

module Observability
  class O11yDelegatedToken
    AUDIENCE = 'gitlab-o11y-delegated'
    PURPOSE_CLAIM = 'https://gitlab.org/claims/o11y/purpose'
    PURPOSE_MCP = 'mcp'
    TTL = 60.seconds

    def self.encode(user:, o11y_settings:, purpose: PURPOSE_MCP)
      new(user: user, o11y_settings: o11y_settings, purpose: purpose).encode
    end

    def initialize(user:, o11y_settings:, purpose:)
      @user = user
      @o11y_settings = o11y_settings
      @purpose = purpose
    end

    def encode
      ::JWT.encode(
        claims,
        signing_key.keypair,
        ::Doorkeeper::OpenidConnect.signing_algorithm.to_s,
        { typ: 'JWT', kid: signing_key.kid }
      )
    end

    private

    attr_reader :user, :o11y_settings, :purpose

    def claims
      now = Time.current.to_i

      {
        'iss' => Gitlab.config.gitlab.url,
        'sub' => user.id.to_s,
        'aud' => AUDIENCE,
        'iat' => now,
        'exp' => now + TTL.to_i,
        'jti' => SecureRandom.uuid,
        'email' => user.email,
        'email_verified' => user.primary_email_verified?,
        PURPOSE_CLAIM => purpose,
        O11yBffSession::O11Y_INSTANCE_CLAIM => o11y_settings.o11y_service_url
      }
    end

    def signing_key
      ::Doorkeeper::OpenidConnect.signing_key
    end
  end
end
