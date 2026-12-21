# frozen_string_literal: true

module Types
  module SecretsManagement
    # rubocop:disable Graphql/AuthorizeTypes -- CiVariablesSecretsMigrationRunResolver returns this only to users who can manage CI/CD variables and create secrets
    class CiVariablesSecretsMigrationRunType < BaseObject
      graphql_name 'CiVariablesSecretsMigrationRun'
      description 'Migration of CI/CD variables to secrets.'

      include Gitlab::Utils::StrongMemoize

      authorize_granular_token parent_authorizes: :read_variable

      field :id, ::Types::GlobalIDType[::SecretsManagement::CiVariablesMigration::Run],
        null: false,
        description: 'Global ID of the migration.'

      field :state, Types::SecretsManagement::CiVariablesSecretsMigrationRunStateEnum,
        null: false,
        description: 'State of the migration.'

      field :waiting_count, GraphQL::Types::Int,
        null: false,
        description: 'Number of variables whose secret is waiting to be created or being created. ' \
          'Includes the open variables of an interrupted migration.'

      field :created_count, GraphQL::Types::Int,
        null: false,
        description: 'Number of variables whose secret was created.'

      field :failed_count, GraphQL::Types::Int,
        null: false,
        description: 'Number of variables whose secret could not be created.'

      field :items, Types::SecretsManagement::CiVariablesSecretsMigrationItemType.connection_type,
        null: false,
        description: 'Variables selected in the migration, in the order they are processed.'

      field :duo_sessions, [Types::SecretsManagement::CiVariablesSecretsMigrationDuoSessionType],
        null: false,
        experiment: { milestone: '19.7' },
        description: 'GitLab Duo sessions that update the jobs to use the secrets, in the order they started. ' \
          'Kept for an hour.'

      def state
        object.stale? ? 'interrupted' : object.state
      end

      def waiting_count
        state_counts.values_at('waiting', 'creating').sum
      end

      def created_count
        state_counts['created']
      end

      def failed_count
        state_counts['failed']
      end

      def items
        object.items.order_by_id_asc
      end

      def duo_sessions
        ::SecretsManagement::CiVariablesMigration::DuoSessions.new(object).with_progress
      end

      private

      def state_counts
        Hash.new(0).merge(object.items.count_by_state)
      end
      strong_memoize_attr :state_counts
    end
    # rubocop:enable Graphql/AuthorizeTypes
  end
end
