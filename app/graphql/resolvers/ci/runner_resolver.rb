# frozen_string_literal: true

module Resolvers
  module Ci
    class RunnerResolver < BaseResolver
      type Types::Ci::RunnerType, null: true
      description 'Runner information.'

      argument :id,
        type: ::Types::GlobalIDType[::Ci::Runner],
        required: true,
        description: 'Runner ID.'

      def resolve(id:)
        gid = GitlabSchema.parse_gid(id, expected_type: ::Ci::Runner)

        # Batched so the preloads below run once over every runner in the document
        BatchLoader::GraphQL.for(gid.model_id.to_i).batch(key: :runner) do |runner_ids, loader|
          runners = ::Ci::Runner.id_in(runner_ids).to_a
          # `RunnerPolicy` denies everything to anonymous users, so there is nothing to preload for them.
          ::Ci::Preloaders::RunnerPolicyPreloader.new(runners, current_user).execute if current_user
          # Single-object fields skip the field extension's boundary preload, so we run it over the batch
          ::Gitlab::Graphql::Authz::BoundaryExtractors::Preloader
            .preload_boundaries(::Types::Ci::RunnerType, runners, context)

          runners.each { |runner| loader.call(runner.id, runner) }
        end
      end
    end
  end
end
