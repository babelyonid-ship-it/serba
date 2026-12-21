# frozen_string_literal: true

module Gitlab
  module Graphql
    module Loaders
      module Ai
        module Governance
          # Batch loads the links of AI governance sessions, with one query per kind across a page.
          # Sessions are ClickHouse row hashes, not ActiveRecord models, so this is keyed by
          # `workflow_id` instead of building on `LazyRelationLoader`.
          class SessionLinksLoader
            MODELS = {
              merge_request: ::Ai::DuoWorkflows::WorkflowMergeRequest,
              note: ::Ai::DuoWorkflows::WorkflowNote,
              pipeline: ::Ai::DuoWorkflows::WorkflowPipeline,
              work_item: ::Ai::DuoWorkflows::WorkflowWorkItem
            }.freeze

            def initialize(kind, workflow_id, exclude_session_events: false)
              @kind = kind
              @model = MODELS.fetch(kind)
              @workflow_id = workflow_id
              @exclude_session_events = exclude_session_events
            end

            def find
              # Sessions from external agents have no workflow and no links.
              return [] unless workflow_id

              batch_key = ["ai-governance-session-#{kind}-links", exclude_session_events]

              BatchLoader::GraphQL.for(workflow_id.to_i).batch(key: batch_key, default_value: []) do |ids, loader|
                scope = model.where(workflow_id: ids) # rubocop:disable CodeReuse/ActiveRecord -- batch lookup on an indexed column
                scope = scope.without_session_events if exclude_session_events

                scope.group_by(&:workflow_id).each do |id, links|
                  loader.call(id, links.sort_by(&:id))
                end
              end
            end

            private

            attr_reader :kind, :model, :workflow_id, :exclude_session_events
          end
        end
      end
    end
  end
end
