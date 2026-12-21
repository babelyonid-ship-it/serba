# frozen_string_literal: true

module ArtifactRegistry
  module Resources
    class RpmSigningKeys < SigningKeys
      # @param slug [String]
      # @param limit [Integer, nil]
      # @param cursor [String, nil]
      # @return [ArtifactRegistry::Page, nil] nil when AR does not resolve the namespace
      def rpm_signing_keys(slug:, limit: nil, cursor: nil)
        guard_segments!(slug: slug)

        query = { limit: limit, cursor: cursor }.compact

        nil_on_missing(log: true, slug: slug) do
          response = user_request(:get, rpm_signing_keys_path(slug), slug: slug, query: query)
          rows = signing_key_rows(response, slug: slug)
          cursors = link_cursors(response, slug: slug)

          Page.new(
            nodes: rows.map { |attributes| SigningKey.new(attributes) },
            next_cursor: cursors[:next],
            prev_cursor: cursors[:prev]
          )
        end
      end

      # @param slug [String]
      # @param id [String]
      # @return [ArtifactRegistry::SigningKey, nil] nil for a missing key or a malformed id
      def rpm_signing_key(slug:, id:)
        guard_segments!(slug: slug)
        return if malformed_deep_link?(id)

        nil_on_missing do
          response = user_request(:get, rpm_signing_key_path(slug, id), slug: slug)

          signing_key(response, slug: slug)
        end
      end

      # @note AR picks rsa3072 when algorithm is nil. A POST is never retried, so a lost 201 leaves a key the
      #   caller did not see.
      def create_rpm_signing_key(slug:, name:, algorithm: nil)
        create_signing_key(rpm_signing_keys_path(slug), slug: slug, name: name, algorithm: algorithm)
      end

      def set_default_rpm_signing_key(slug:, id:)
        set_default_signing_key(rpm_signing_key_path(slug, id), slug: slug, id: id)
      end

      def delete_rpm_signing_key(slug:, id:)
        delete_signing_key(rpm_signing_key_path(slug, id), slug: slug, id: id)
      end
    end
  end
end
