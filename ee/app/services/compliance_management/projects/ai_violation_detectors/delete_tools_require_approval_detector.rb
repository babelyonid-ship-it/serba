# frozen_string_literal: true

module ComplianceManagement
  module Projects
    module AiViolationDetectors
      # Flags a Delete-category tool that an agent ran without a person approving it.
      #
      # The decision uses what was recorded on the call when it ran, not the tool rules as they are
      # when the job runs, so later rule changes cannot hide or invent a violation: the tool the Duo
      # Workflow Service or the GitLab CLI recorded, or, for a shell call the GitLab CLI synced,
      # whether GitLab found at ingest that its command deletes something.
      class DeleteToolsRequireApprovalDetector < BaseDetector
        TOOL_INVOKED_EVENT = 'ai_tool_invoked'
        # A pre-approved tool configuration let the call run without asking. By product decision, the
        # other sources don't count: a person or session approval, or an automatic one (`auto_mode`,
        # `pretooluse_hook`), which this control does not cover yet.
        UNAPPROVED_SOURCE = 'preapproved_config'
        # The GitLab CLI sends this when Claude Code allowed each command of a shell call without asking,
        # by a prefix rule or because the command only reads. Only a command that deletes something counts.
        UNAPPROVED_SHELL_SOURCE = 'preapproved_subcommands'
        # Claude Code names an MCP server's tool `mcp__<server>__<tool>`, and a Claude organization
        # connector's tool `mcp__claude_ai_<connector>__<tool>`. The GitLab MCP server docs name both
        # `GitLab`, and users who add the server themselves often name it `gitlab`.
        CLAUDE_CODE_GITLAB_MCP_TOOL = /\Amcp__(?:claude_ai_)?gitlab__(?<tool>[\w-]+)\z/i
        # The prefix the MCP server docs set in their example of the `X-Gitlab-Mcp-Server-Tool-Name-Prefix`
        # header, which the server adds to every tool name it lists.
        DOCUMENTED_TOOL_NAME_PREFIX = 'gitlab_'

        class << self
          # @note Only Delete-category built-in tools and other names, such as MCP tools, cost a query or a
          #   job. A GitLab CLI session's tool names come from the user's computer, so it counts only what
          #   GitLab classified at ingest and GitLab MCP server tools, which GitLab classifies like Duo's.
          def candidate?(audit_event)
            return false unless audit_event.event_name == TOOL_INVOKED_EVENT
            return false unless audit_event.workflow_id || audit_event.ai_governance_session_id

            details = details_of(audit_event)
            tool_name = details['tool_name']
            return false unless unapproved?(details)
            return false unless tool_name.is_a?(String) && tool_name.present?
            return details['destructive_command'] == true if details.key?('destructive_command')
            return CLAUDE_CODE_GITLAB_MCP_TOOL.match?(tool_name) unless audit_event.workflow_id

            !built_in_non_delete_tool?(tool_name)
          end

          def details_keys
            %w[tool_name approval_source destructive_command]
          end

          private

          # @note Claude Code also allows read-only commands this way, so the shell source counts only for a
          #   call GitLab classified at ingest, which decides whether it deletes something.
          def unapproved?(details)
            case details['approval_source']
            when UNAPPROVED_SOURCE then true
            when UNAPPROVED_SHELL_SOURCE then details.key?('destructive_command')
            else false
            end
          end

          # @note Built-in names take precedence over MCP aliases in ToolCallNames, so this matches
          #   what the detector decides for them.
          def built_in_non_delete_tool?(tool_name)
            registry = ::Ai::ToolRules::Registry

            registry.all_tool_names.include?(tool_name) && registry.action_type_for[tool_name] != :destroy
          end
        end

        private

        # @note A shell call the GitLab CLI synced is decided by the `destructive_command` GitLab set
        #   when it ingested the call. Other tools are named and classified the way the Tool management
        #   tab and the control name them, so a violation is raised for exactly the tools the control
        #   counts as Delete-category.
        def violation?
          return details['destructive_command'] == true if details.key?('destructive_command')

          resolved = ::Ai::Governance::ToolCallNames.new(project).resolve(governed_spelling(details['tool_name']))

          resolved[:governed] && resolved[:action_type] == :destroy
        end

        # @note A GitLab MCP server tool that Claude Code called takes the spelling the Duo Workflow
        #   Service records for the same tool, so it is counted exactly as a Duo call to it is. Only a
        #   tool the server serves is renamed, because some `gitlab_` names are Duo tools of their own,
        #   which another server's tool of the same name must not take the category of.
        def governed_spelling(tool_name)
          match = CLAUDE_CODE_GITLAB_MCP_TOOL.match(tool_name)
          return tool_name unless match

          tool = served_tool(match[:tool])
          return tool_name unless tool

          "#{::Ai::DuoWorkflows::McpConfigService::MCP_SERVER_TOOL_PREFIX}#{tool}"
        end

        def served_tool(name)
          names = ::Ai::ToolRules::GovernedMcpTools.for(project.root_ancestor).names

          [name, name.delete_prefix(DOCUMENTED_TOOL_NAME_PREFIX)].find { |candidate| names.include?(candidate) }
        end
      end
    end
  end
end
