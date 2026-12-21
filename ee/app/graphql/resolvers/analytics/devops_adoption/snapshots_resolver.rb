# frozen_string_literal: true

module Resolvers
  module Analytics
    module DevopsAdoption
      class SnapshotsResolver < BaseResolver
        authorize_granular_token permissions: :read_devops_adoption,
          boundaries: [
            { boundary: :display_namespace, boundary_type: :group },
            { boundary: :instance, boundary_type: :instance, assignable_when: [:admin] }
          ]

        type Types::Analytics::DevopsAdoption::SnapshotType.connection_type, null: true

        argument :end_time_before,
          ::Types::TimeType,
          required: false,
          description: 'Filter to snapshots with month end before the provided date.'

        argument :end_time_after,
          ::Types::TimeType,
          required: false,
          description: 'Filter to snapshots with month end after the provided date.'

        def resolve(end_time_after: nil, end_time_before: nil)
          return [] unless authorize(object)

          params = {
            end_time_after: end_time_after,
            end_time_before: end_time_before,
            namespace_id: object.namespace_id
          }

          ::Analytics::DevopsAdoption::SnapshotsFinder.new(params: params).execute
        end

        private

        def authorize(enabled_namespace)
          if enabled_namespace.display_namespace
            Ability.allowed?(current_user, :read_devops_adoption, enabled_namespace.display_namespace)
          else
            Ability.allowed?(current_user, :read_devops_adoption, :global)
          end
        end
      end
    end
  end
end
