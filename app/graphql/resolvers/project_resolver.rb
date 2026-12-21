# frozen_string_literal: true

module Resolvers
  class ProjectResolver < BaseResolver
    def self.target_type
      'project'
    end

    include FullPathResolver

    type Types::ProjectType, null: true

    def resolve(full_path:)
      # A query can ask for many projects through aliases, so preload the policy data of all of them at once
      # instead of loading it while each one is authorized. One project gains nothing, so it skips the preload.
      model_by_full_path(Project, full_path, preload_key: :project_policy) do |projects|
        next if projects.size <= 1

        ::Preloaders::ProjectPolicyPreloader.new(projects, current_user).execute
        ActiveRecord::Associations::Preloader.new(
          records: projects, associations: [:project_feature, { namespace: :route }]
        ).call
      end
    end

    def self.complexity_multiplier(_args)
      0
    end
  end
end
