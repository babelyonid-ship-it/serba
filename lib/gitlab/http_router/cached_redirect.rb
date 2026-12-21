# frozen_string_literal: true

module Gitlab
  module HttpRouter
    # A redirect to object storage that the HTTP Router follows through the Cloudflare cache,
    # in place of the client.
    #
    # https://gitlab.com/gitlab-org/cells/http-router/-/blob/main/docs/cached-redirect.md
    class CachedRedirect
      REQUEST_HEADER = 'HTTP_X_GITLAB_HTTP_ROUTER_ACCEPT'
      RESPONSE_HEADER = 'X-Gitlab-Http-Router-Cache'
      CAPABILITY = 'cached-redirect'
      HMAC_ALGORITHM = 'SHA256'
      HMAC_KEY = 'gitlab-http-router-cached-redirect'
      DEFAULT_TTL = 30.days
      TOKEN = /\A[A-Za-z0-9._-]+\z/

      def self.accepted?(request)
        request.get? && request.env[REQUEST_HEADER].to_s.split(',').map(&:strip).include?(CAPABILITY)
      end

      # @note Without a checksum the content under one key could change, and nothing is built.
      def self.build(id:, checksum:, tags: [], ttl: DEFAULT_TTL)
        new(id: id, checksum: checksum, tags: tags, ttl: ttl) if checksum.present?
      end

      def initialize(id:, checksum:, tags: [], ttl: DEFAULT_TTL)
        unless [id, *tags].all? { |token| TOKEN.match?(token) }
          raise ArgumentError, 'id and tags can only have letters, digits, ".", "_" and "-"'
        end

        @id = id
        @checksum = checksum
        @tags = tags
        @ttl = ttl
      end

      # @note The HMAC makes the key impossible to guess. A response that names the key of another
      #   file would replace that file in the cache.
      def key
        "#{id}-#{OpenSSL::HMAC.hexdigest(HMAC_ALGORITHM, secret, "#{id}/#{checksum}")}"
      end

      def header_value
        %(ttl=#{ttl.to_i}, key="#{key}", tags="#{tags.join(' ')}")
      end

      private

      attr_reader :id, :checksum, :tags, :ttl

      def secret
        db_key_base = ::Gitlab::Encryption::KeyProvider[:db_key_base].encryption_key.secret

        OpenSSL::HMAC.hexdigest(HMAC_ALGORITHM, db_key_base, HMAC_KEY)
      end
    end
  end
end
