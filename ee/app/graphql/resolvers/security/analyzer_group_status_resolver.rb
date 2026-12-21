# frozen_string_literal: true

module Resolvers
  module Security
    class AnalyzerGroupStatusResolver < BaseResolver
      include Gitlab::Graphql::Authorize::AuthorizeResource

      type Types::Security::AnalyzerGroupStatusType, null: true

      authorize :read_security_inventory

      description 'Resolves analyzer status information for a group.'

      def resolve(**args)
        # Group lists preload the statuses through `ResolvesGroups`.
        # The finder appends the missing types, so it gets a copy.
        if object.association(:analyzer_group_statuses).loaded?
          return find_statuses(object, args, object.analyzer_group_statuses.to_a.dup)
        end

        BatchLoader::GraphQL.for(object).batch(key: :analyzer_group_statuses) do |groups, loader|
          statuses_by_group = ::Security::AnalyzerNamespaceStatus.by_namespace(groups).group_by(&:namespace_id)

          groups.each do |group|
            loader.call(group, find_statuses(group, args, statuses_by_group.fetch(group.id, [])))
          end
        end
      end

      private

      def find_statuses(group, args, statuses)
        ::Security::AnalyzerGroupStatusFinder.new(group, args, statuses: statuses).execute
      end
    end
  end
end
