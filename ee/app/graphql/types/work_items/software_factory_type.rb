# frozen_string_literal: true

module Types
  module WorkItems
    # rubocop:disable Graphql/AuthorizeTypes -- authorized through the parent work item widget
    class SoftwareFactoryType < BaseObject
      graphql_name 'WorkItemSoftwareFactory'
      description 'Represents the Software Factory state of a work item.'

      authorize_granular_token parent_authorizes: :read_work_item

      def self.authorization_scopes
        super + [:ai_workflows]
      end

      field :can_send, GraphQL::Types::Boolean,
        null: false,
        calls_gitaly: true,
        scopes: [:api, :read_api, :ai_workflows],
        experiment: { milestone: '19.7' },
        description: 'Indicates the current user can send the work item to the Software Factory. ' \
          'True only when a send passes all checks of `workItemSendToSoftwareFactory`, and an active ' \
          'automation has the `software_factory_enabled` rule. With the `ai_catalog_dap_factories` feature flag ' \
          'enabled, the checks read the triage status of the enabled Software Factory version of the project. ' \
          'Otherwise, or without an enabled version, they read `.gitlab-dap-factory.yml` on the default branch. ' \
          'An active automation must start on that status for the type of the work item.'

      field :in_factory, GraphQL::Types::Boolean,
        null: false,
        scopes: [:api, :read_api, :ai_workflows],
        experiment: { milestone: '19.7' },
        description: 'Indicates the work item is in the Software Factory: the work item is open, AI planning ' \
          'is enabled, and an active automation starts on its current status, or an active automation for a ' \
          'status ran on it. A work item moved back to an earlier status stays in the Software Factory.',
        method: :in_factory?

      field :stages, [GraphQL::Types::String],
        null: false,
        calls_gitaly: true,
        feature_category: :dap_triggers,
        if_unauthorized: [].freeze,
        scopes: [:api, :read_api, :ai_workflows],
        experiment: { milestone: '19.8' },
        directives: granular_scope_directive(
          permissions: [:read_code, :read_ai_catalog_software_factory],
          boundary: :project, boundary_type: :project
        ),
        description: 'Keys of the software factory stages whose status is the current status of the work item, ' \
          'in stage order. Empty when the work item is not in the software factory, or when the user cannot read ' \
          'the code and the software factory of the project. A work item in the Ship ' \
          'status is closed and still returns `ship`. Returns only `triage`, `plan`, `build`, `verify`, ' \
          '`review`, and `ship`. When the stage is `triage`, the work item has a Workplan, and the Workplan is not ' \
          'being generated or waiting for input, returns `plan`.'

      def can_send
        object.sendable_by?(current_user)
      end

      def stages
        project = object.project
        return [] unless Ability.allowed?(current_user, :read_code, project) &&
          Ability.allowed?(current_user, :read_ai_catalog_software_factory, project)

        object.stages
      end
    end
    # rubocop:enable Graphql/AuthorizeTypes
  end
end
