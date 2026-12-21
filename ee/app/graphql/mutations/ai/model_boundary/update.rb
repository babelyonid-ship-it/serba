# frozen_string_literal: true

module Mutations
  module Ai
    module ModelBoundary
      class Update < BaseMutation
        graphql_name 'AiModelBoundaryUpdate'
        description 'Replaces the model boundary of a group, a project or the instance. Returns a ' \
          'resource-not-available error and saves nothing if the `model_boundary` feature flag is disabled ' \
          'for the top-level group, or for the instance when `instance` is `true`.'

        include ::Resolvers::Ai::ModelBoundary::LevelLookup

        authorize_granular_token permissions: :update_model_boundary,
          boundaries: [
            { boundary_argument: :full_path, boundary_type: :project },
            { boundary_argument: :full_path, boundary_type: :group },
            { boundary: :instance, boundary_type: :instance, assignable_when: [:admin] }
          ]

        argument :full_path, GraphQL::Types::ID,
          required: false,
          description: 'Full path of the group or project. Required unless `instance` is true.'

        argument :instance, GraphQL::Types::Boolean,
          required: false,
          description: 'Whether to update the boundary of the instance. Not available on GitLab.com.'

        argument :excluded_developer_countries, [GraphQL::Types::String],
          required: false,
          default_value: [],
          replace_null_with_default: true,
          validates: { length: { maximum: ::Ai::ModelBoundaryLists::MAX_LIST_ENTRIES } },
          description: "ISO 3166-1 alpha-2 codes of the developer countries to exclude " \
            "(maximum is #{::Ai::ModelBoundaryLists::MAX_LIST_ENTRIES})."

        argument :blocked_families, [GraphQL::Types::String],
          required: false,
          default_value: [],
          replace_null_with_default: true,
          validates: { length: { maximum: ::Ai::ModelBoundaryLists::MAX_LIST_ENTRIES } },
          description: "Model families to block, as exact, case-sensitive catalog names " \
            "(maximum is #{::Ai::ModelBoundaryLists::MAX_LIST_ENTRIES})."

        argument :blocked_providers, [GraphQL::Types::String],
          required: false,
          default_value: [],
          replace_null_with_default: true,
          validates: { length: { maximum: ::Ai::ModelBoundaryLists::MAX_LIST_ENTRIES } },
          description: "Providers to block, as exact, case-sensitive catalog names " \
            "(maximum is #{::Ai::ModelBoundaryLists::MAX_LIST_ENTRIES})."

        argument :blocked_models, [::Types::Ai::ModelBoundary::BlockedModelInputType],
          required: false,
          default_value: [],
          replace_null_with_default: true,
          validates: { length: { maximum: ::Ai::ModelBoundaryLists::MAX_LIST_ENTRIES } },
          description: "Base models to block, as exact, case-sensitive catalog names, with the reason for each " \
            "(maximum is #{::Ai::ModelBoundaryLists::MAX_LIST_ENTRIES})."

        field :boundary, ::Types::Ai::ModelBoundary::BoundaryType,
          null: true,
          description: 'Boundary after the update.'

        def resolve(full_path: nil, instance: nil, **lists)
          level = find_level!(full_path: full_path, instance: instance, save: true)

          result = ::Ai::ModelBoundary::UpdateService.new(level, current_user, **lists).execute

          boundary = ::Ai::ModelBoundary::Chain.for(level, saved: result.payload) if result.success?

          { boundary: boundary, errors: result.errors }
        end
      end
    end
  end
end
