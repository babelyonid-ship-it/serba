# frozen_string_literal: true

module EE
  module Types
    module WorkItemType # rubocop:disable Gitlab/BoundedContexts -- Types::WorkItemType is CE class
      extend ActiveSupport::Concern

      prepended do
        field :promoted_to_epic_url, GraphQL::Types::String, null: true,
          description: 'URL of the epic that the work item has been promoted to.'

        field :blocking_count, GraphQL::Types::Int, null: false,
          method: :blocking_issues_count,
          description: 'Count of items the work item is blocking.'

        field :blocked_by_count, GraphQL::Types::Int, null: false,
          description: 'Count of items blocking the work item.'

        field :duo_workflow_links,
          resolver: ::Resolvers::Ai::DuoWorkflows::WorkItemDuoWorkflowLinksResolver,
          description: 'GitLab Duo Agent Platform sessions linked to the work item.' do
            extension ::Gitlab::Graphql::Limit::FieldCallCount, limit: 1
          end

        field :agent_presence, ::Types::Ai::DuoWorkflows::AgentPresenceType,
          null: true,
          experiment: { milestone: '19.6' },
          description: 'Agent attribution for a work item created by a GitLab Duo Agent Platform session. ' \
            'Available to anyone who can read the work item; `userPermissions.readDuoWorkflow` tells whether ' \
            'the session itself can be opened. Returns null when no session created the work item.'
      end

      def blocked_by_count
        ::Gitlab::Graphql::Aggregations::WorkItems::LazyLinksAggregate.new(context, object.id) { |count| count || 0 }
      end

      def agent_presence
        BatchLoader::GraphQL.for(object.id).batch do |work_item_ids, loader|
          workflows = ::Ai::DuoWorkflows::WorkItemAgentPresenceFinder.new(current_user, work_item_ids).execute
            .index_by(&:presence_work_item_id)

          work_item_ids.each { |id| loader.call(id, workflows[id]) }
        end
      end
    end
  end
end
