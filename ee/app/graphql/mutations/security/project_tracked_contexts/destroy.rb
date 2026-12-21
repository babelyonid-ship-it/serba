# frozen_string_literal: true

module Mutations
  module Security
    module ProjectTrackedContexts
      class Destroy < BaseMutation
        graphql_name 'SecurityRefsUntrack'

        argument :ref_ids, [::Types::GlobalIDType[::Security::ProjectTrackedContext]],
          required: true,
          description: 'Global IDs of the tracked refs to stop tracking.'

        field :untracked_ref_ids, [GraphQL::Types::ID],
          null: true,
          description: 'Global IDs of refs that were successfully untracked.'

        authorize :delete_security_project_tracked_ref

        authorize_granular_token permissions: :delete_security_project_tracked_ref, boundary_type: :project,
          per_target: true

        def resolve(ref_ids:)
          tracked_contexts = GlobalID::Locator.locate_many(ref_ids, ignore_missing: true)
          ActiveRecord::Associations::Preloader.new(records: tracked_contexts, associations: :project).call
          tracked_contexts_by_id = tracked_contexts.index_by(&:id)

          authorize_granular_token_targets!(tracked_contexts.map(&:project).uniq)

          raise_resource_not_available_error! unless ref_ids.all? { |id| tracked_contexts_by_id.key?(id.model_id.to_i) }
          tracked_contexts.each { |tracked_context| authorize!(tracked_context) }

          ref_ids.each_with_object({ untracked_ref_ids: [], errors: [] }) do |ref_gid, response|
            tracked_context = tracked_contexts_by_id[ref_gid.model_id.to_i]

            result = ::Security::ProjectTrackedContexts::DestroyService.new(
              tracked_context: tracked_context,
              current_user: current_user
            ).execute

            if result.success?
              response[:untracked_ref_ids] << ref_gid
            else
              response[:errors] << result.message
            end
          end
        end
      end
    end
  end
end
