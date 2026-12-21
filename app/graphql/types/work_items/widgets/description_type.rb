# frozen_string_literal: true

module Types
  module WorkItems
    module Widgets
      # Disabling widget level authorization as it might be too granular
      # and we already authorize the parent work item
      # rubocop:disable Graphql/AuthorizeTypes
      class DescriptionType < BaseObject
        graphql_name 'WorkItemWidgetDescription'
        description 'Represents a description widget'

        authorize_granular_token parent_authorizes: :read_work_item

        implements ::Types::WorkItems::WidgetInterface

        field :description, GraphQL::Types::String,
          null: true,
          description: 'Description of the work item.'
        field :edited, GraphQL::Types::Boolean,
          null: false,
          description: 'Whether the description has been edited since the work item was created.',
          method: :edited?
        field :last_edited_at, ::Types::TimeType,
          null: true,
          description: 'Timestamp of when the work item\'s description was last edited.'
        field :last_edited_by, ::Types::UserType,
          null: true,
          description: 'User that made the last edit to the work item\'s description.'
        field :task_completion_status, ::Types::TaskCompletionStatus, null: false,
          description: 'Task completion status of the work item.'

        # Not a `markdown_field`, which renders one work item at a time. Rendering redacts the description's
        # references, so a list would repeat those lookups for every work item on the page.
        field :description_html, GraphQL::Types::String,
          null: true,
          complexity: 5,
          description: 'GitLab Flavored Markdown rendering of `description`.'

        def description_html
          BatchLoader::GraphQL.for(object.work_item).batch(key: current_user) do |work_items, loader|
            ::WorkItems::DescriptionRenderer.new(user: current_user).render(work_items)

            work_items.each { |work_item| loader.call(work_item, work_item.redacted_description_html) }
          end
        end
      end
      # rubocop:enable Graphql/AuthorizeTypes
    end
  end
end
