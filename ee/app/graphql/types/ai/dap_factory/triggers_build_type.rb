# frozen_string_literal: true

module Types
  module Ai
    module DapFactory
      # rubocop:disable Graphql/AuthorizeTypes -- authorized by the field that returns it
      class TriggersBuildType < BaseObject
        graphql_name 'DapFactoryTriggersBuild'
        feature_category :dap_triggers
        authorize_granular_token parent_authorizes: :read_ai_catalog_software_factory
        description 'Outcome of the last triggers build of a Software Factory enabled in a project.'

        # The cache keeps reasons, not text, so the reader's locale words them.
        ERROR_MESSAGES = {
          'no_user' => -> { s_('DapSoftwareFactory|The user who started the trigger build no longer exists.') },
          'no_configuration' => -> {
            s_('DapSoftwareFactory|The Software Factory version could not be read. Publish it again.')
          },
          'retries_exhausted' => -> {
            s_('DapSoftwareFactory|The triggers could not be built after several attempts.')
          },
          'unavailable' => -> {
            s_('DapSoftwareFactory|The Software Factory is not available for this project. No triggers were changed.')
          },
          'forbidden' => -> { s_('DapSoftwareFactory|The user cannot manage flow triggers. No triggers were changed.') }
        }.freeze
        GENERIC_ERROR_MESSAGE = -> { s_('DapSoftwareFactory|The triggers could not be built.') }

        field :status, TriggersBuildStatusEnum,
          null: false,
          description: 'Outcome of the triggers build.'

        field :version, GraphQL::Types::String,
          null: true,
          description: 'Version of the Software Factory that was built.'

        field :finished_at, Types::TimeType,
          null: true,
          description: 'Timestamp of when the triggers build finished.'

        field :retrying, GraphQL::Types::Boolean,
          null: false,
          method: :retrying?,
          description: 'Indicates another attempt to build the triggers is scheduled.'

        field :message, GraphQL::Types::String,
          null: true,
          description: 'Why the triggers build stopped, when its status is `FAILED`.'

        field :failures, [TriggersBuildFailureType],
          null: false,
          description: 'Triggers that could not be built.'

        def message
          return unless object.status == ::Ai::DapFactory::ReconcileResult::FAILED

          ERROR_MESSAGES.fetch(object.reason, GENERIC_ERROR_MESSAGE).call
        end
      end
      # rubocop:enable Graphql/AuthorizeTypes
    end
  end
end
