# frozen_string_literal: true

module Gitlab
  module Auth
    module OauthAccessTokenFinder
      # @note Expiry, revocation and scopes are left to the caller.
      # @raise [TokenNotFoundError] for a token it can't find
      # @raise [UnauthorizedError] for an invalid composite identity
      def self.find!(raw_token)
        oauth_token = ::Authn::Tokens::IamOauthToken.from_jwt(raw_token)

        unless oauth_token
          oauth_token = OauthAccessToken.by_token(raw_token)
          raise TokenNotFoundError unless oauth_token

          oauth_token.revoke_previous_refresh_token!
        end

        ::Gitlab::Auth::Identity.link_from_oauth_token(oauth_token).tap do |identity|
          raise UnauthorizedError if identity && !identity.valid?
        end

        oauth_token
      end
    end
  end
end
