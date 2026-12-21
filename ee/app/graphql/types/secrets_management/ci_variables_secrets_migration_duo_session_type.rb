# frozen_string_literal: true

module Types
  module SecretsManagement
    # rubocop:disable Graphql/AuthorizeTypes -- CiVariablesSecretsMigrationRunType returns this only to users who can manage CI/CD variables and create secrets
    class CiVariablesSecretsMigrationDuoSessionType < BaseObject
      graphql_name 'CiVariablesSecretsMigrationDuoSession'
      description 'GitLab Duo session that updates the jobs that use the migrated CI/CD variables.'

      authorize_granular_token parent_authorizes: :read_variable

      field :id, GraphQL::Types::String,
        null: false,
        hash_key: :session_id,
        description: 'ID of the session, to start it again.'

      field :workflow_id, ::Types::GlobalIDType[::Ai::DuoWorkflows::Workflow],
        null: true,
        description: 'Global ID of the session. Null when the session did not start.'

      field :status, Types::Ai::DuoWorkflows::WorkflowStatusEnum,
        null: true,
        description: 'Status of the session. Null when the session did not start.'

      field :secret_names, [GraphQL::Types::String],
        null: false,
        description: 'Names of the secrets the session updates the jobs for.'

      field :merge_request, Types::MergeRequestType,
        null: true,
        description: 'Draft merge request the session opened. Null until it is open.'

      field :error, GraphQL::Types::String,
        null: true,
        description: 'Reason the session did not start. Null when it started.'

      field :error_reason, Types::SecretsManagement::CiVariablesSecretsMigrationDuoSessionErrorReasonEnum,
        null: true,
        description: 'Code of the reason the session did not start. Null when it started.'

      def secret_names
        object[:migrated].map { |secret| secret.fetch(:secret_name) }
      end

      def error_reason
        return unless object[:error]

        reason = object[:error_reason].to_s
        reasons = CiVariablesSecretsMigrationDuoSessionErrorReasonEnum
        reasons::DESCRIPTIONS.key?(reason.to_sym) ? reason : reasons::FALLBACK
      end

      def workflow_id
        return unless object[:workflow_id]

        ::Gitlab::GlobalId.build(model_name: ::Ai::DuoWorkflows::Workflow.name, id: object[:workflow_id])
      end
    end
    # rubocop:enable Graphql/AuthorizeTypes
  end
end
