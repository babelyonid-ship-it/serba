# frozen_string_literal: true

module Types
  module Ai
    module ModelBoundary
      # rubocop: disable Graphql/AuthorizeTypes -- LevelAccess authorizes the level in the resolver and mutation before this value object is built
      class BoundaryType < ::Types::BaseObject
        graphql_name 'AiModelBoundary'
        description 'Model boundary of an instance, group or project.'

        authorize_granular_token permissions: :read_model_boundary,
          boundaries: [
            { boundary: :level, boundary_type: :project },
            { boundary: :level, boundary_type: :group },
            { boundary: :instance, boundary_type: :instance, assignable_when: [:admin] }
          ]

        include ::Gitlab::Utils::StrongMemoize

        field :policy_version, GraphQL::Types::Int, null: false,
          description: 'Number of times the boundary was saved at its level.'

        field :excluded_developer_countries, [::Types::Ai::ModelBoundary::ExcludedCountryType], null: false,
          description: 'Developer countries whose models are blocked.'

        # rubocop:disable GraphQL/ExtractType -- the field names are fixed by the model boundary contract
        field :blocked_families, [::Types::Ai::ModelBoundary::BlockedFamilyType], null: false,
          description: 'Model families that are blocked.'

        field :blocked_providers, [::Types::Ai::ModelBoundary::BlockedProviderType], null: false,
          description: 'Providers that are blocked.'

        field :blocked_models, [::Types::Ai::ModelBoundary::BlockedModelType], null: false,
          description: 'Base models that are blocked, with the reason for each.'
        # rubocop:enable GraphQL/ExtractType

        # The page previews unsaved changes over the whole roster, so it reads the roster in one page. The roster is
        # built in memory from the catalog, which is far smaller than this.
        field :models, ::Types::Ai::ModelBoundary::ModelType.connection_type, null: true,
          max_page_size: 1_000,
          description: 'GitLab-hosted base models and what the boundary does to each. ' \
            'Null when the model catalog is unavailable.'

        field :summary, ::Types::Ai::ModelBoundary::SummaryType, null: true,
          description: 'Counts of allowed and blocked models. Null when the model catalog is unavailable.'

        def policy_version
          object.own_boundary.policy_version
        end

        def models
          roster
        end

        def summary
          blocked = roster.reject { |entry| entry.status == 'allowed' }

          {
            total: roster.size,
            allowed: roster.size - blocked.size,
            blocked_by_rule: blocked.group_by(&:rule).map { |rule, entries| { rule: rule, count: entries.size } }
          }
        end

        private

        def roster
          result = ::Ai::ModelBoundary::RosterService.new(object, current_user).execute
          raise GraphQL::ExecutionError, result.message if result.error?

          result.payload
        end
        strong_memoize_attr :roster
      end
      # rubocop: enable Graphql/AuthorizeTypes
    end
  end
end
