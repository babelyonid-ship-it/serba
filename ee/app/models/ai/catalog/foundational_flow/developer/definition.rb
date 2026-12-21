# frozen_string_literal: true

module Ai
  module Catalog
    class FoundationalFlow
      module Developer
        module Definition
          module_function

          REFERENCE = 'developer/v1'
          private_constant :REFERENCE

          # Shared by the version resolver and `chat_engine_flow_config`, so they cannot name different versions.
          CHAT_ENGINE_FLOW_VERSION = '^4.0.0'
          private_constant :CHAT_ENGINE_FLOW_VERSION

          def developer_flow?(workflow_definition)
            ::Ai::Catalog::FoundationalFlow.canonical_reference(workflow_definition) == REFERENCE
          end

          def continuable_sessions_enabled?(root_ancestor:)
            ::Feature.enabled?(:duo_developer_continuable_sessions, root_ancestor) &&
              !!root_ancestor&.duo_beta_flows_enabled?
          end

          def chat_engine_flow_config
            flow_config_id, flow_config_schema_version = REFERENCE.split('/', 2)

            {
              flow_config_id: flow_config_id,
              flow_config_schema_version: flow_config_schema_version,
              flow_version: CHAT_ENGINE_FLOW_VERSION
            }
          end

          def configuration
            {
              foundational_flow_reference: REFERENCE,
              display_name: s_(
                "FoundationalFlow|Developer"
              ),
              description: s_(
                "FoundationalFlow|Turn feedback into actionable merge requests or issues."
              ),
              feature_maturity: "ga",
              avatar: "gitlab-duo-flow.png",
              agent_privileges: [
                ::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_WRITE_FILES,
                ::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_ONLY_GITLAB,
                ::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_WRITE_GITLAB,
                ::Ai::DuoWorkflows::Workflow::AgentPrivileges::RUN_COMMANDS,
                ::Ai::DuoWorkflows::Workflow::AgentPrivileges::USE_GIT
              ],
              required_agent_privileges: [
                ::Ai::DuoWorkflows::Workflow::AgentPrivileges::READ_WRITE_FILES,
                ::Ai::DuoWorkflows::Workflow::AgentPrivileges::RUN_COMMANDS
              ],
              environment: "web",
              triggers: [
                ::Ai::FlowTrigger::EVENT_TYPES[:assign],
                ::Ai::FlowTrigger::EVENT_TYPES[:mention]
              ],
              goal_templates: ::Ai::Catalog::GoalTemplates::Developer,
              closing_work_item_resolver: ->(workflow:) do
                ::Ai::Catalog::GoalTemplates::Developer::ImplementWorkItem.closing_work_item(workflow)
              end,
              accepts_trigger_goal: true,
              schedulable: true,
              user_memory: true,
              flow_version: '^3.0.0',
              # 4.0.0 rests after each turn instead of ending, so the session can be
              # continued, and reads the inbox. Version and inbox must agree, so both use one check.
              flow_version_resolver: ->(container:, user:, additional_context:) do
                [REFERENCE, CHAT_ENGINE_FLOW_VERSION] if developer_4?(container, user)
              end,
              reads_inbox_resolver: ->(container:, user:, additional_context:) { developer_4?(container, user) },
              ai_feature: "duo_developer"
            }
          end

          def developer_4?(container, user)
            root_namespace = container&.root_ancestor

            ::Feature.enabled?(:duo_developer_4_ci, user) ||
              ::Feature.enabled?(:duo_developer_4_ci, root_namespace) ||
              continuable_sessions_enabled?(root_ancestor: root_namespace)
          end
        end
      end
    end
  end
end
