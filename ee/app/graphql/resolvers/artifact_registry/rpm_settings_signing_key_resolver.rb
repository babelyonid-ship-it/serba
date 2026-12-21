# frozen_string_literal: true

module Resolvers
  module ArtifactRegistry
    class RpmSettingsSigningKeyResolver < BaseResolver
      # Bounds aliased re-selection per field (see gitlab-org/gitlab#624954).
      extension ::Gitlab::Graphql::Limit::FieldCallCount, limit: 1

      type ::Types::ArtifactRegistry::RpmSigningKeyType, null: true

      private

      def resolve_artifact_registry
        id = key_id
        return if id.blank?

        slug = artifact_registry_organization.artifact_registry_resolved_slug
        return if slug.nil?

        read_artifact_registry_or_nil { artifact_registry_client.rpm_signing_key(slug: slug, id: id) }
      end

      def key_id
        presented_settings.signing_key_id
      end

      def artifact_registry_organization
        presented_settings.organization
      end

      def presented_settings
        object
      end
    end
  end
end
