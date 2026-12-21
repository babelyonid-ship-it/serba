# frozen_string_literal: true

module Authn
  module OauthApplications
    # Creates the OAuth application for a Client ID Metadata Document URL the first
    # time someone in the organization connects the client.
    class CreateFromClientMetadataDocumentService
      include Gitlab::Loggable

      RATE_LIMIT_KEY = :oauth_client_id_metadata_document_registration
      IP_RATE_LIMIT_KEY = :oauth_client_id_metadata_document_registration_by_ip

      def initialize(url:, organization:, user:, request:)
        @url = url
        @organization = organization
        @user = user
        @request = request
      end

      def execute
        application = find_application
        return success(application) if application

        throttled_key = throttled_rate_limit_key
        if throttled_key
          return log_failed(ServiceResponse.error(
            message: _('Too many new OAuth clients. Try again later.'),
            reason: :rate_limited,
            payload: { retry_after: ::Gitlab::ApplicationRateLimiter.period_for(throttled_key).to_i }
          ))
        end

        result = FetchClientMetadataDocumentService.new(url).execute
        return log_failed(result) if result.error?

        create_application(result.payload)
      end

      private

      attr_reader :url, :organization, :user, :request

      # @note Keyed by user and by IP, so one person with several accounts can't
      #   multiply the limit. A throttled request is logged to auth.log. The user key goes
      #   first: an IP-throttled request costs that user one, but a user already over their
      #   limit never spends the IP's shared allowance.
      def throttled_rate_limit_key
        return RATE_LIMIT_KEY if throttled?(RATE_LIMIT_KEY, scope: { user: user })

        IP_RATE_LIMIT_KEY if throttled?(IP_RATE_LIMIT_KEY, scope: { ip: request.ip })
      end

      def throttled?(key, scope:)
        ::Gitlab::ApplicationRateLimiter.throttled_request?(request, user, key, scope: scope)
      end

      def find_application
        ::Authn::OauthApplication.find_by_cimd_url(organization, url)
      end

      def create_application(document)
        application = ::Authn::OauthApplication.create(
          name: application_name(document[:client_name]),
          redirect_uri: document[:redirect_uris].join("\n"),
          scopes: ::Gitlab::Auth::MCP_SCOPE.to_s,
          confidential: false,
          cimd_url: url,
          organization: organization
        )

        if application.persisted?
          log_created(application)
          return success(application)
        end

        log_failed(ServiceResponse.error(
          message: "Client ID Metadata Document is not valid: #{application.errors.full_messages.to_sentence}",
          reason: :invalid_document
        ))
      rescue ActiveRecord::RecordNotUnique
        # A concurrent request created the application for this URL first.
        success(find_application)
      end

      # @note The host is the part of the client_id the client cannot fake, so the
      #   consent screen shows it next to the self-reported name.
      def application_name(client_name)
        "#{client_name} (#{URI.parse(url).host})"
      end

      # @note The application has no owner, so this log is the only record of who
      #   caused it to be created.
      def log_created(application)
        Gitlab::AppLogger.info(build_structured_payload_labkit(
          message: 'Created OAuth application from Client ID Metadata Document',
          :cimd_url => url, :application_id => application.id,
          Labkit::Fields::GL_ORGANIZATION_ID => organization.id, Labkit::Fields::GL_USER_ID => user.id
        ))

        nil
      end

      # @note Without this, an admin has no record of why a client could not connect.
      def log_failed(response)
        Gitlab::AppLogger.warn(build_structured_payload_labkit(
          message: 'Could not create OAuth application from Client ID Metadata Document',
          :cimd_url => url,
          Labkit::Fields::ERROR_TYPE => response.reason, Labkit::Fields::ERROR_MESSAGE => response.message,
          Labkit::Fields::GL_ORGANIZATION_ID => organization.id, Labkit::Fields::GL_USER_ID => user.id
        ))

        response
      end

      def success(application)
        ServiceResponse.success(payload: { application: application })
      end
    end
  end
end
