# frozen_string_literal: true

module ArtifactRegistry
  module Resources
    class SigningKeys < Base
      ALGORITHMS = %w[rsa3072 rsa4096].freeze
      REQUIRED_KEYS = %w[id name algorithm fingerprint public_key].freeze

      private

      def create_signing_key(path, slug:, name:, algorithm:)
        guard_segments!(slug: slug)
        guard_present!(name: name)

        if algorithm && ALGORITHMS.exclude?(algorithm)
          raise ArgumentError, "algorithm must be one of: #{ALGORITHMS.join(', ')}"
        end

        body = { name: name, algorithm: algorithm }.compact
        response = user_request(:post, path, slug: slug, body: body)

        raise_unexpected_success(response, slug: slug) unless response.status == 201

        signing_key(response, slug: slug)
      end

      def set_default_signing_key(path, slug:, id:)
        guard_segments!(slug: slug, id: id)

        response = user_request(:patch, path, slug: slug, body: { default: true })

        raise_unexpected_success(response, slug: slug) unless response.status == 200

        signing_key(response, slug: slug)
      end

      # @note False on AR's 404 not_found, so a repeated delete still succeeds. AR answers that 404
      #   for a missing key and also for a namespace it does not resolve, with the format's hosting off, or that
      #   the caller cannot read. Nothing is deleted in any of these.
      def delete_signing_key(path, slug:, id:)
        guard_segments!(slug: slug, id: id)

        response = user_request(:delete, path, slug: slug)

        raise_unexpected_success(response, slug: slug) unless response.status == 204

        true
      rescue ApiError => e
        return false if e.status == 404 && e.code == 'not_found'

        raise
      end

      def signing_key(response, slug:)
        attributes = success_body(response, expected: Hash, slug: slug)

        raise_unexpected_success(response, slug: slug) if malformed_signing_key?(attributes)

        SigningKey.new(attributes)
      end

      def signing_key_rows(response, slug:)
        rows = enveloped_list(response, 'signing_keys', slug: slug)

        if rows.any? { |row| malformed_signing_key?(row) }
          raise_unexpected_success(response, slug: slug, list_class: rows.class.name)
        end

        rows
      end

      # @note GraphQL key types read these as non-null and algorithm as an enum of ALGORITHMS; AR keeps
      #   repositories_count >= 0.
      def malformed_signing_key?(attributes)
        blank_required_keys?(attributes, *REQUIRED_KEYS) ||
          ALGORITHMS.exclude?(attributes['algorithm']) ||
          [true, false].exclude?(attributes['default']) ||
          !non_negative_integer?(attributes['repositories_count'])
      end
    end
  end
end
