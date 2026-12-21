# frozen_string_literal: true

module Types
  module Security
    class TriageAndRemediationCoverageCountersType < BaseObject # rubocop:disable Graphql/AuthorizeTypes -- Authorization is done in the resolver
      graphql_name 'TriageAndRemediationCoverageCounters'
      description 'Triage and remediation coverage counters for a namespace.'

      authorize_granular_token permissions: :read_security_scan_profiles,
        boundary: :group, boundary_type: :group

      Adapter = Struct.new(
        :enabled_count, :auto_count, :flow_missing_count,
        :needs_attention_count, :not_enabled_count, :group,
        keyword_init: true
      )

      def self.authorization_scopes
        super + [:ai_workflows]
      end

      field :enabled_count, GraphQL::Types::Int,
        null: false,
        experiment: { milestone: '19.5' },
        description: 'Count of unarchived projects in the group where triage and remediation is enabled ' \
          'and does not need attention, under the project badge rules.',
        scopes: [:api, :read_api, :ai_workflows]

      field :auto_count, GraphQL::Types::Int,
        null: false,
        experiment: { milestone: '19.5' },
        description: 'Count of unarchived projects in the group where the trigger type is attached and ' \
          'set to automatic.',
        scopes: [:api, :read_api, :ai_workflows]

      field :flow_missing_count, GraphQL::Types::Int,
        null: false,
        experiment: { milestone: '19.6' },
        description: 'Count of unarchived projects in the group where the trigger type is attached but ' \
          'the AI flow behind it is missing.',
        scopes: [:api, :read_api, :ai_workflows]

      field :needs_attention_count, GraphQL::Types::Int,
        null: false,
        experiment: { milestone: '19.7' },
        description: 'Count of unarchived projects in the group that need attention under the project badge rules.',
        scopes: [:api, :read_api, :ai_workflows]

      field :not_enabled_count, GraphQL::Types::Int,
        null: false,
        experiment: { milestone: '19.7' },
        description: 'Count of unarchived projects in the group where triage and remediation is not enabled ' \
          'under the project badge rules.',
        scopes: [:api, :read_api, :ai_workflows]
    end
  end
end
