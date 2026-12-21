# frozen_string_literal: true

module Resolvers
  module Ai
    module ModelBoundary
      module LevelLookup
        private

        def find_level!(full_path:, instance:, save: false)
          ::Ai::ModelBoundary::LevelAccess
            .new(current_user, full_path: full_path, instance: instance, save: save)
            .authorized_level
        rescue ::Ai::ModelBoundary::LevelAccess::Unavailable
          raise_resource_not_available_error!
        rescue ::Ai::ModelBoundary::LevelAccess::InvalidTarget => e
          raise ::Gitlab::Graphql::Errors::ArgumentError, e.message
        end
      end
    end
  end
end
