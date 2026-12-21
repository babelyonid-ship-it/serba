# frozen_string_literal: true

module Types
  module Ai
    module DapFactory
      # rubocop:disable Graphql/AuthorizeTypes -- authorized by the field that returns it
      class TriggersBuildFailureType < BaseObject
        graphql_name 'DapFactoryTriggersBuildFailure'
        feature_category :dap_triggers
        authorize_granular_token parent_authorizes: :read_ai_catalog_software_factory
        description 'Trigger that the last triggers build of a Software Factory could not build.'

        field :key, GraphQL::Types::String,
          null: false,
          hash_key: 'factory_key',
          description: 'Key of the trigger in the Software Factory definition.'

        field :stage, GraphQL::Types::String,
          null: true,
          description: 'Stage of the trigger. `null` for a trigger that belongs to no stage.'

        field :reason, GraphQL::Types::String,
          null: true,
          description: 'Machine-readable reason the trigger could not be built. Not a stable set of values.'

        field :message, GraphQL::Types::String,
          null: true,
          description: 'Why the trigger could not be built.'

        field :trigger_paused, GraphQL::Types::Boolean,
          null: false,
          description: 'Indicates the existing trigger was paused because its flow is missing or invalid.'

        # @note Messages from the flow trigger services are cached as they are. Only this reason is ours to word.
        def message
          reason = ::Ai::DapFactory::ReconcileService::FLOW_NOT_ENABLED_REASON
          return object['message'] unless object['reason'] == reason && object['flow']

          format(s_('DapSoftwareFactory|%{flow} cannot run in this project.'), flow: object['flow'])
        end

        def trigger_paused
          object['trigger_paused'] || false
        end
      end
      # rubocop:enable Graphql/AuthorizeTypes
    end
  end
end
