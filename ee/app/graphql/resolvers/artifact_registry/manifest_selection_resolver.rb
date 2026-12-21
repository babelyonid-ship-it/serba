# frozen_string_literal: true

module Resolvers
  module ArtifactRegistry
    class ManifestSelectionResolver < BaseResolver
      include ::ArtifactRegistry::FiltersLists
      include ::ArtifactRegistry::ResolvesOnArtifact
      include ::ArtifactRegistry::ResolvesSelection

      type ::Types::ArtifactRegistry::ManifestSelectionType, null: true

      accepts_list_filters noun: 'manifests', milestone: '19.7', search: false

      argument :sort, ::Types::ArtifactRegistry::ManifestSortEnum,
        required: false,
        default_value: ManifestsResolver::DEFAULT_SORT,
        replace_null_with_default: true,
        experiment: { milestone: '19.7' },
        description: 'Sort manifests by the criteria, as the manifests connection does. ' \
          'Defaults to publication date descending.'

      argument :include_referrers, GraphQL::Types::Boolean,
        required: false,
        default_value: false,
        replace_null_with_default: true,
        experiment: { milestone: '19.7' },
        description: 'Include referrer manifests, as the manifests connection does. Defaults to false.'

      argument :include_children, GraphQL::Types::Boolean,
        required: false,
        default_value: true,
        replace_null_with_default: true,
        experiment: { milestone: '19.8' },
        description: 'Include untagged children of multi-arch indexes, as the manifests connection does. ' \
          'Defaults to true.'

      private

      def resolve_artifact_registry(sort:, include_referrers:, include_children:, **filters)
        spend_selection_budget!

        artifact_registry_client.manifests_selection(
          slug: artifact_registry_slug,
          repository_name: presented_repository.name,
          format: presented_repository.format,
          image_id: presented_artifact.id,
          include_referrers: include_referrers,
          include_children: include_children,
          **sort,
          **filters
        )
      end
    end
  end
end
