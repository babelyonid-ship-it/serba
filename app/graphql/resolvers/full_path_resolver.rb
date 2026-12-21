# frozen_string_literal: true

module Resolvers
  module FullPathResolver
    extend ActiveSupport::Concern

    included do
      argument :full_path, GraphQL::Types::ID,
        required: true,
        description: "Full path of the #{target_type}. For example, `gitlab-org/gitlab-foss`."
    end

    def model_by_full_path(model, full_path, preload_key: nil, &preload)
      ::Gitlab::Graphql::Loaders::FullPathModelLoader.new(model, full_path).find(preload_key: preload_key, &preload)
    end
  end
end
