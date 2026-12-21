# frozen_string_literal: true

module Resolvers
  module ArtifactRegistry
    class MatchingVersionsCountResolver < BaseResolver
      include ::ArtifactRegistry::FiltersLists

      extension ::Gitlab::Graphql::Limit::FieldCallCount, limit: 1

      type ::Types::ArtifactRegistry::ListCountType, null: true

      accepts_list_filters noun: 'versions', milestone: '19.7', search: true

      private

      # @note Every failed read resolves null with no error, so a count never fails the list it sits beside.
      #   The list filters arrive under the client keywords.
      def resolve_artifact_registry(**filters)
        read_artifact_registry_or_nil do
          artifact_registry_client.versions_count(
            slug: artifact_registry_slug,
            repository_name: presented_repository.name,
            format: presented_repository.format,
            package_id: presented_artifact.id,
            **filters
          )
        end
      end

      # @return [Organizations::Organization]
      def artifact_registry_organization
        presented_artifact.organization
      end

      # @return [ArtifactRegistry::RepositoryPresenter]
      def presented_repository
        presented_artifact.repository
      end

      # @note `Resolvers::BaseResolver#object` unwraps the presenter, dropping the repository and organization.
      # @return [ArtifactRegistry::ArtifactPresenter]
      def presented_artifact
        @object
      end
    end
  end
end
