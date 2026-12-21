# frozen_string_literal: true

module Resolvers
  module Ai
    module ModelBoundary
      class BoundaryResolver < BaseResolver
        include LevelLookup

        authorize_granular_token permissions: :read_model_boundary,
          boundaries: [
            { boundary_argument: :full_path, boundary_type: :project },
            { boundary_argument: :full_path, boundary_type: :group },
            { boundary: :instance, boundary_type: :instance, assignable_when: [:admin] }
          ]

        type ::Types::Ai::ModelBoundary::BoundaryType, null: true
        description 'Model boundary of a group, a project or the instance.'

        argument :full_path, GraphQL::Types::ID,
          required: false,
          description: 'Full path of the group or project. Required unless `instance` is true.'

        argument :instance, GraphQL::Types::Boolean,
          required: false,
          description: 'Whether to return the boundary of the instance. Not available on GitLab.com.'

        def resolve(full_path: nil, instance: nil)
          ::Ai::ModelBoundary::Chain.for(find_level!(full_path: full_path, instance: instance))
        end
      end
    end
  end
end
