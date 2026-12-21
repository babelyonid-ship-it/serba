# frozen_string_literal: true

module Resolvers
  module Ai
    class ProjectClassicChatAccessResolver < BaseResolver
      type ::GraphQL::Types::Boolean, null: false

      feature_category :duo_chat

      alias_method :project, :object

      def resolve
        return false unless current_user

        # The ability reads the cascading `duo_features_enabled` setting of each project.
        # Batch it, so that a list of projects does not run those queries once per project.
        BatchLoader::GraphQL.for(project).batch(key: current_user) do |projects, loader, args|
          ::Preloaders::Projects::CascadingSettingPreloader.new(projects, :duo_features_enabled).execute

          projects.each do |project|
            loader.call(project, Ability.allowed?(args[:key], :access_duo_classic_chat, project))
          end
        end
      end
    end
  end
end
