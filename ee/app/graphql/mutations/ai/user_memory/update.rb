# frozen_string_literal: true

module Mutations
  module Ai
    module UserMemory
      class Update < BaseMutation
        graphql_name 'AiUserMemoryUpdate'
        description 'Updates the current user\'s AI memory for a given namespace or organization scope.'

        argument :namespace_id, ::Types::GlobalIDType[::Namespace],
          required: false,
          description: 'Global ID of the root namespace (top-level group) to scope the memory. ' \
            'On self-managed, the namespace\'s organization is used as the actual container. ' \
            'Exactly one of `namespaceId` or `organizationId` is required.'

        argument :organization_id, ::Types::GlobalIDType[::Organizations::Organization],
          required: false,
          description: 'Global ID of the organization to scope the memory. Self-managed only. ' \
            'Exactly one of `namespaceId` or `organizationId` is required.'

        argument :content, GraphQL::Types::String,
          required: :nullable,
          description: 'New memory content. Pass null to clear the memory.'

        argument :version, GraphQL::Types::String,
          required: :nullable,
          description: 'Version of the memory the update is based on, from `AiUserMemory.version`. ' \
            'Pass null if no memory was loaded. The update is refused if the memory changed since.',
          experiment: { milestone: '19.8' }

        validates exactly_one_of: [:namespace_id, :organization_id]

        authorize_granular_token permissions: :update_ai_user_memory,
          boundary: :user, boundary_type: :user

        field :user_memory, Types::Ai::UserMemory::UserMemoryType,
          null: true,
          description: 'Updated user memory record. Null when memory is cleared.',
          experiment: { milestone: '19.7' }

        field :conflict, GraphQL::Types::Boolean,
          null: true,
          description: 'Indicates the update was refused because the memory changed since the given `version`. ' \
            '`userMemory` then holds the current memory, or null if none is stored.',
          experiment: { milestone: '19.8' },
          feature_category: :duo_agent_platform

        def resolve(content:, version:, namespace_id: nil, organization_id: nil)
          raise_resource_not_available_error! unless current_user
          raise_resource_not_available_error! unless Feature.enabled?(:duo_user_memory, current_user)

          scope = namespace_id ? find_namespace!(namespace_id) : find_organization!(organization_id)
          service = ::Ai::UserMemory::Service.new(current_user, access_token: context[:access_token])

          raise_resource_not_available_error! unless service.container(scope, write: true)

          expected_version = version.nil? ? ::Ai::UserMemory::Service.version_for(nil) : version
          result = service.write!(scope, content, expected_version: expected_version)

          {
            user_memory: result,
            conflict: false,
            errors: []
          }
        rescue ActiveRecord::StaleObjectError => e
          stored = e.record if e.record&.persisted?

          {
            user_memory: stored,
            conflict: true,
            errors: ['The memory changed since you last loaded it.']
          }
        rescue ActiveRecord::RecordInvalid => e
          # Return the stored state, not the rejected attributes; nil when nothing is stored yet.
          errors = e.record.errors.full_messages
          stored = e.record.tap(&:restore_attributes) if e.record.persisted?

          { user_memory: stored, conflict: false, errors: errors }
        end

        private

        def find_namespace!(namespace_id)
          namespace = ::Gitlab::Graphql::Lazy.force(
            GitlabSchema.find_by_gid(namespace_id)
          )

          raise_resource_not_available_error! unless namespace
          raise_resource_not_available_error! unless namespace.root? && namespace.group_namespace?

          namespace
        end

        def find_organization!(organization_id)
          organization = ::Gitlab::Graphql::Lazy.force(
            GitlabSchema.find_by_gid(organization_id)
          )

          raise_resource_not_available_error! unless organization

          organization
        end
      end
    end
  end
end
