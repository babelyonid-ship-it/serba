# frozen_string_literal: true

module Ai
  module Catalog
    class FoundationalFlow
      module GitlabDuo
        # The surface-neutral GitLab Duo assistant answering @GitLabDuo mentions on issues.
        # Billed and counted as its own flow; the AI Gateway config is shared with Slack.
        # https://gitlab.com/groups/gitlab-org/-/work_items/25258
        module Definition
          module_function

          REFERENCE = 'gitlab_duo/v1'
          # The Slack assistant's stable config, whose GitLab write tools need no GitLab MCP server. The experimental
          # config only has MCP write tools, which Rails sends to Slack sessions alone.
          FLOW_CONFIG = 'slack_assistant/v1'
          FLOW_CONFIG_VERSION = '^1.0.0'
          AgentPrivileges = ::Ai::DuoWorkflows::Workflow::AgentPrivileges
          private_constant :REFERENCE, :FLOW_CONFIG, :FLOW_CONFIG_VERSION, :AgentPrivileges

          def configuration
            {
              foundational_flow_reference: REFERENCE,
              display_name: s_("FoundationalFlow|GitLab Duo"),
              description: s_("FoundationalFlow|Answers questions when GitLab Duo is mentioned in a comment."),
              avatar: "gitlab-duo-flow.png",
              feature_maturity: "experimental",
              feature_flag: "gitlab_duo_mention_flow",
              # Runs on Workhorse with the mentioning user's own permissions, so it needs no service account.
              requires_enablement: false,
              # It answers as a chat agent with the Slack assistant's config, so it uses the Agentic Chat model setting.
              ai_feature: "duo_agent_platform_agentic_chat",
              flow_version: ::Ai::Catalog::FoundationalFlow::DEFAULT_FLOW_VERSION,
              # A comment has nowhere to show a tool approval, so everything is pre-approved.
              agent_privileges: [
                AgentPrivileges::READ_ONLY_GITLAB,
                AgentPrivileges::READ_WRITE_GITLAB,
                AgentPrivileges::START_FLOWS
              ],
              pre_approved_agent_privileges: [
                AgentPrivileges::READ_ONLY_GITLAB,
                AgentPrivileges::READ_WRITE_GITLAB,
                AgentPrivileges::START_FLOWS
              ],
              goal_templates: ::Ai::Catalog::GoalTemplates::GitlabDuo,
              allow_agent_to_request_user: false,
              environment: "ambient",
              coding_environment: "none",
              triggers: [],
              supported_events: [],
              flow_version_resolver: ->(container:, user:, additional_context:) do
                [FLOW_CONFIG, FLOW_CONFIG_VERSION]
              end
            }
          end
        end
      end
    end
  end
end
