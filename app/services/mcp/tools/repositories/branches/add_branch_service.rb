# frozen_string_literal: true

module Mcp
  module Tools
    module Repositories
      module Branches
        class AddBranchService < Base::GraphqlService
          extend ::Gitlab::Utils::Override

          register_version VERSIONS[:v0_1_0], {
            toolset: :repository,
            human_description: 'Create a new branch in a GitLab repository.',
            description: <<~DESC.strip,
              Add a branch to a GitLab project from a source ref. This creates the branch on GitLab, not in a
              local checkout: if you have the project checked out locally, use local git to create a branch
              instead. To create a branch and commit files to it in one step, use add_commit.

              Examples:
              - Use branch and ref to create a new branch from an existing branch or commit SHA
            DESC
            annotations: {
              title: 'Create branch',
              readOnlyHint: false,
              destructiveHint: false,
              idempotentHint: true,
              openWorldHint: true
            },
            input_schema: {
              type: 'object',
              properties: {
                url: {
                  type: 'string',
                  description: 'GitLab URL of the project. Provide this, or project_id.'
                },
                project_id: {
                  type: 'string',
                  description: 'ID or path of the project. Required if url is not provided.'
                },
                branch: {
                  type: 'string',
                  description: 'Name of the new branch'
                },
                ref: {
                  type: 'string',
                  description: 'Branch name or commit SHA to create the new branch from'
                }
              },
              required: %w[branch ref],
              additionalProperties: false
            }
          }

          override :tool_aliases
          def self.tool_aliases
            ['create_branch']
          end

          protected

          def graphql_tool_class
            Mcp::Tools::Repositories::Branches::AddBranchTool
          end

          def perform_v0_1_0(arguments)
            execute_graphql_tool(arguments)
          end
        end
      end
    end
  end
end

Mcp::Tools::Repositories::Branches::AddBranchService.prepend_mod
