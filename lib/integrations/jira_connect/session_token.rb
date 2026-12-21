# frozen_string_literal: true

module Integrations
  module JiraConnect
    # A short-lived Connect JWT that GitLab signs with the installation shared
    # secret, for a Jira user that a Forge Invocation Token identified.
    class SessionToken
      EXPIRES_IN = 15.minutes

      def initialize(installation, account_id)
        @installation = installation
        @account_id = account_id
      end

      def for_url(url, base_url)
        encode(Atlassian::Jwt.create_query_string_hash(url, 'GET', base_url))
      end

      def for_context(expires_at: nil)
        encode(Atlassian::JiraConnect::Jwt::Symmetric::CONTEXT_QSH_STRING, expires_at)
      end

      private

      attr_reader :installation, :account_id

      def encode(qsh, expires_at = nil)
        issued_at = Time.current.to_i

        Atlassian::Jwt.encode(
          {
            iss: installation.client_key,
            sub: account_id,
            iat: issued_at,
            exp: expires_at || (issued_at + EXPIRES_IN.to_i),
            qsh: qsh,
            Atlassian::JiraConnect::Jwt::Symmetric::GITLAB_MINTED_CLAIM => true
          },
          installation.shared_secret
        )
      end
    end
  end
end
