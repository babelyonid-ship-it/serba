# frozen_string_literal: true

module Observability
  class O11yInstanceClient
    Error = Class.new(StandardError)
    ConfigurationError = Class.new(Error)
    NetworkError = Class.new(Error)
    AccessDeniedError = Class.new(Error)

    class ResponseError < Error
      attr_reader :status

      def initialize(message, status:)
        super(message)
        @status = status
      end
    end

    OPEN_TIMEOUT = 5
    READ_TIMEOUT = 15
    MAX_RESPONSE_BYTES = 5.megabytes
    SOURCE_TYPE_HEADER = 'X-Gitlab-Source-Type'

    def initialize(o11y_settings:, user:, source_type:)
      @o11y_settings = o11y_settings
      @user = user
      @source_type = source_type
    end

    def get(path, query: {})
      request(path) { |url, options| Gitlab::HTTP.get(url, query: query.compact, **options) }
    end

    def post(path, body:)
      request(path, headers: { 'Content-Type' => 'application/json' }) do |url, options|
        Gitlab::HTTP.post(url, body: Gitlab::Json.dump(body), **options)
      end
    end

    private

    attr_reader :o11y_settings, :user, :source_type

    def request(path, headers: {})
      authorize!

      parse(yield(url_for(path), http_options(headers)))
    rescue *Gitlab::HTTP::HTTP_ERRORS, Gitlab::HTTP::SilentModeBlockedError => e
      raise NetworkError, "Observability request failed (#{e.class.name})"
    end

    def authorize!
      return if Ability.allowed?(user, :read_observability_portal, o11y_settings.group)

      Gitlab::ErrorTracking.track_and_raise_exception(
        AccessDeniedError.new('You do not have access to Observability for this group'),
        user_id: user.id
      )
    end

    def http_options(headers)
      {
        headers: request_headers.merge(headers),
        follow_redirects: false,
        open_timeout: OPEN_TIMEOUT,
        read_timeout: READ_TIMEOUT,
        timeout: READ_TIMEOUT,
        max_bytes: MAX_RESPONSE_BYTES,
        allow_local_requests: allow_local_requests?
      }
    end

    def request_headers
      {
        'Accept' => 'application/json',
        'Authorization' => "Bearer #{O11yDelegatedToken.encode(user: user, o11y_settings: o11y_settings)}",
        SOURCE_TYPE_HEADER => source_type.to_s
      }
    end

    def url_for(path)
      raise ArgumentError, 'path must be absolute' unless path.start_with?('/') && !path.start_with?('//')

      URI.join(base_url, path).to_s
    end

    def base_url
      uri = URI.parse(o11y_settings.o11y_service_url.to_s)
      valid = uri.host.present? && (uri.is_a?(URI::HTTPS) || (Rails.env.development? && uri.is_a?(URI::HTTP)))
      raise ConfigurationError, 'Observability is not configured for this group' unless valid

      uri.to_s
    rescue URI::InvalidURIError
      raise ConfigurationError, 'Observability is not configured for this group'
    end

    def parse(response)
      body = response.body.to_s
      data = body.present? ? Gitlab::Json::SafeParser.parse(body) : {}

      return data['data'] if response.success? && data.is_a?(Hash)

      raise ResponseError.new(error_message(data, response), status: response.code.to_i)
    rescue JSON::ParserError
      raise ResponseError.new("Observability returned an unreadable response (HTTP #{response.code})",
        status: response.code.to_i)
    end

    def error_message(data, response)
      error = data['error'] if data.is_a?(Hash)
      message = error['message'] if error.is_a?(Hash)

      message.presence || "Observability request failed (HTTP #{response.code})"
    end

    def allow_local_requests?
      Rails.env.development? ||
        Rails.env.test? ||
        ::Gitlab::CurrentSettings.allow_local_requests_from_web_hooks_and_services?
    end
  end
end
