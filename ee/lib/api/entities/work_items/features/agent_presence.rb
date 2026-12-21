# frozen_string_literal: true

module API
  module Entities
    module WorkItems
      module Features
        # Mirrors the GraphQL `DuoWorkflowAgentPresence` type. The work item is already authorized, so the
        # session-level fields are hidden unless the user can read the session itself.
        class AgentPresence < Grape::Entity
          CAN_READ_SESSION = ->(presence, options) do
            Ability.allowed?(options[:current_user], :read_duo_workflow, presence.workflow)
          end

          class UserPermissions < Grape::Entity
            expose :read_duo_workflow,
              documentation: { type: 'Boolean', example: true } do |presence, options|
                CAN_READ_SESSION.call(presence, options)
              end
          end

          expose :session_id,
            documentation: {
              type: 'String', example: 'gid://gitlab/Ai::DuoWorkflows::Workflow/1',
              desc: 'Global ID of the session that created the object.'
            } do |presence|
              presence.workflow.to_gid.to_s
            end

          expose :session_web_path,
            documentation: {
              type: 'String', example: '/gitlab-org/gitlab/-/automate/agent-sessions/1',
              desc: 'Web path of the session. Null unless the current user can read the session.'
            },
            expose_nil: true do |presence, options|
              presence.session_web_path if CAN_READ_SESSION.call(presence, options)
            end

          expose :agent_name,
            documentation: {
              type: 'String', example: 'Developer Agent', desc: 'Name of the agent that ran the session.'
            },
            expose_nil: true

          expose :agent_catalog_web_path,
            documentation: {
              type: 'String', example: '/explore/ai-catalog/agents/1',
              desc: 'Web path of the agent in the AI Catalog. Null when the agent has no catalog profile.'
            },
            expose_nil: true

          expose :source_type,
            documentation: {
              type: 'String', example: 'slack', desc: 'Type of source that initiated the session.'
            },
            expose_nil: true

          expose :source_link,
            documentation: {
              type: 'String', example: 'https://slack.com/archives/C123/p456',
              desc: 'URL or deep link to where the session was triggered from. ' \
                'Null unless the current user can read the session.'
            },
            expose_nil: true do |presence, options|
              presence.source_link if CAN_READ_SESSION.call(presence, options)
            end

          expose :trigger_source,
            documentation: {
              type: 'String', example: 'human', values: ::Ai::DuoWorkflows::Workflow.trigger_sources.keys,
              desc: 'Kind of initiator that started the session.'
            },
            expose_nil: true

          expose :user,
            using: ::API::Entities::UserBasic,
            documentation: {
              type: 'Entities::UserBasic',
              desc: 'User the session ran as. For triggered sessions, the account the trigger runs with.'
            },
            expose_nil: true

          expose :user_permissions,
            using: ::API::Entities::WorkItems::Features::AgentPresence::UserPermissions,
            documentation: {
              type: 'Entities::WorkItems::Features::AgentPresence::UserPermissions',
              desc: 'Permissions of the current user on the session.'
            } do |presence|
              presence
            end
        end
      end
    end
  end
end
