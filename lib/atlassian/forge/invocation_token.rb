# frozen_string_literal: true

# rubocop:disable Gitlab/BoundedContexts -- reuse the existing Atlassian module namespace
module Atlassian
  module Forge
    # Verifies an Atlassian Forge Invocation Token (FIT): an RS256 JWT sent as a
    # bearer token on every Forge Remote call, checked against the Forge JWKS.
    # See https://developer.atlassian.com/platform/forge/remote/essentials/
    class InvocationToken
      include Gitlab::Utils::StrongMemoize
      include Gitlab::Loggable

      ALGORITHM = 'RS256'

      # Fixed `iss` for every FIT; signature + audience are the real controls.
      ISSUER = 'forge/invocation-token'

      # @note A FIT lives 25 seconds, so a slow request or a clock a few seconds
      #   ahead refuses valid calls without a leeway. Only callers that pass
      #   `exp_leeway` get it: the Jira Connect controllers, behind
      #   `jira_connect_forge_fit_exp_leeway`.
      EXP_LEEWAY_SECONDS = 30

      # Forge app ids of the GitLab for Jira Cloud app on the Atlassian Marketplace: commercial and Gov Cloud.
      MARKETPLACE_APP_IDS = %w[
        ari:cloud:ecosystem::app/c4f5ec2d-b153-4df7-bbcd-86910f5ce7ee
        ari:cloud:ecosystem::app/a015781f-8dd1-4316-9ee2-0050824dcf4a
      ].freeze

      # The verified FIT for a bearer token, or nil for any other bearer.
      # With require_audience, a FIT is refused while no Forge app id is
      # configured: without the audience check any Forge app could issue one.
      def self.verified(token, require_audience: false, exp_leeway: 0)
        return if token.blank? || !invocation_token?(token)

        audiences = expected_audiences
        return if require_audience && audiences.empty?

        fit = new(token, audience: audiences, exp_leeway: exp_leeway)
        fit if fit.valid?
      end

      def self.invocation_token?(token)
        _, header = JWT.decode(token, nil, false)
        header['alg'] == ALGORITHM && header['kid'].present?
      rescue JWT::DecodeError
        false
      end

      # @note The application setting wins over gitlab.yml, so a self-managed
      #   instance can point at its own Forge app. Several ids, separated by commas or
      #   new lines, serve one instance from several Forge apps, such as commercial and Gov Cloud.
      def self.expected_audiences
        AppIds.parse(Gitlab::CurrentSettings.jira_forge_app_id).presence ||
          AppIds.parse(Gitlab.config.jira_connect.forge_app_id).presence ||
          marketplace_audiences
      end

      # @note An admin opts in to the Marketplace app with the GitLab.com proxy URL. Without the
      #   opt-in, the admin of any Jira site could link that site to the instance.
      def self.marketplace_audiences
        proxy_url = Gitlab::CurrentSettings.jira_connect_proxy_url.to_s.chomp('/')

        proxy_url == Gitlab.com_url ? MARKETPLACE_APP_IDS : []
      end

      # A blank audience skips the `aud` check (e.g. before the app id is
      # configured); signature, issuer and expiry still apply.
      def initialize(token, audience:, exp_leeway: 0, jwks_client: Atlassian::Forge::JwksClient.new)
        @token = token
        @audience = audience
        @exp_leeway = exp_leeway
        @jwks_client = jwks_client
      end

      def valid?
        claims.present?
      end

      def installation_id
        dig_claim('app', 'installationId')
      end

      def cloud_id
        dig_claim('context', 'cloudId')
      end

      # @note Optional: a trigger or event FIT has no site URL.
      def site_url
        dig_claim('context', 'siteUrl')
      end

      def app_id
        dig_claim('app', 'id')
      end

      # Tenant-scoped Jira REST base, e.g. https://api.atlassian.com/ex/jira/<cloudId>.
      def api_base_url
        dig_claim('app', 'apiBaseUrl')
      end

      def module_type
        dig_claim('app', 'module', 'type')
      end

      def module_key
        dig_claim('app', 'module', 'key')
      end

      def principal
        dig_claim('principal')
      end

      private

      attr_reader :token, :audience, :exp_leeway, :jwks_client

      def claims
        kid = unverified_kid
        return if kid.blank?

        key = jwks_client.verification_key_for(kid)
        return unless key

        JWT.decode(token, key, true, decode_options).first
      rescue JWT::ExpiredSignature
        log_expired
        nil
      rescue JWT::DecodeError, JwksClient::KeyNotFoundError, JwksClient::JwksFetchFailedError => e
        Gitlab::ErrorTracking.track_exception(e)
        nil
      end
      strong_memoize_attr :claims

      def decode_options
        options = {
          algorithm: ALGORITHM,
          verify_expiration: true,
          exp_leeway: exp_leeway,
          verify_iss: true,
          iss: ISSUER
        }

        if audience.present?
          options[:verify_aud] = true
          options[:aud] = audience
        end

        options
      end

      # @note The gem checks expiry before issuer and audience, so a token of
      #   another Forge app lands here too. `aud` lets the dashboard filter it.
      def log_expired
        payload = JWT.decode(token, nil, false).first

        Gitlab::IntegrationsLogger.info(
          build_structured_payload_labkit(
            integration: 'JiraConnect', message: 'Forge invocation token expired',
            expired_duration_s: Time.current.to_f - payload['exp'].to_i, aud: payload['aud']
          )
        )
      end

      def unverified_kid
        _, header = JWT.decode(token, nil, false)
        header['kid']
      rescue JWT::DecodeError
        nil
      end

      def dig_claim(*path)
        claims&.dig(*path)
      end
    end
  end
end
# rubocop:enable Gitlab/BoundedContexts
