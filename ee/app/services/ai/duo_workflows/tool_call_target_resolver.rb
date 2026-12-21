# frozen_string_literal: true

module Ai
  module DuoWorkflows
    # Finds the projects and groups a Duo Workflow tool call names. The Duo Workflow Service's
    # GitLab tools take the MCP server's argument names (`url`, `project_id`, `group_id`), plus the
    # `project_ids` and `group_ids` lists of `attach_security_scan_profile`.
    class ToolCallTargetResolver
      include ::Mcp::Tools::Concerns::GovernanceContainerResolver

      LIST_ARGUMENTS = %w[project_ids group_ids].freeze

      container_arguments project: %i[project_ids project_id], group: %i[group_ids group_id]

      # @param arguments [Hash] the tool call's arguments
      # @return [Array<Project, Group>] the containers found, whether or not the user can read them
      # @raise [ArgumentError] when a single-value argument holds a list, too many identifiers, or a malformed URL
      def containers(arguments)
        declared_containers(arguments.with_indifferent_access).containers
      end

      private

      # @note Only `project_ids` and `group_ids` may hold a list; every other target argument names one container.
      def single_value_argument?(key)
        LIST_ARGUMENTS.exclude?(key.to_s)
      end
    end
  end
end
