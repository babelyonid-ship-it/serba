# frozen_string_literal: true

module Types
  module Security
    class SecurityPostureCountersType < BaseObject # rubocop:disable Graphql/AuthorizeTypes -- Authorization is done in resolver layer
      graphql_name 'SecurityPostureCounters'
      description 'Aggregated security posture counters for a namespace.'

      authorize_granular_token parent_authorizes: :read_security_dashboard

      GroupCounters = Struct.new(:group, :total, :with_scanners, :with_failures, :with_stale, :with_triage_coverage,
        keyword_init: true)

      field :total, GraphQL::Types::Int,
        null: false,
        experiment: { milestone: '19.5' },
        description: 'Total number of unarchived projects in the namespace.'

      field :with_scanners, GraphQL::Types::Int,
        null: false,
        experiment: { milestone: '19.0' },
        description: 'Number of unarchived projects with at least one security scanner configured.'

      field :with_failures, GraphQL::Types::Int,
        null: false,
        experiment: { milestone: '19.0' },
        description: 'Number of unarchived projects with at least one failed scan.'

      field :with_stale, GraphQL::Types::Int,
        null: false,
        experiment: { milestone: '19.0' },
        description: 'Number of unarchived projects with at least one stale scan.'

      field :with_triage_coverage, GraphQL::Types::Int,
        null: true,
        directives: granular_scope_directive(
          permissions: :read_security_scan_profiles, boundary: :group, boundary_type: :group),
        experiment: { milestone: '19.5' },
        description: 'Count of unarchived projects in the group with at least one triage and remediation ' \
          'trigger enabled.'

      def with_triage_coverage
        return unless Ability.allowed?(current_user, :read_security_scan_profiles, object.group)

        object.with_triage_coverage
      end
    end
  end
end
