# frozen_string_literal: true

module Resolvers
  module Ai
    class DuoChatUnavailableReasonResolver < BaseResolver
      include Gitlab::Graphql::Authorize::AuthorizeResource

      feature_category :duo_chat

      type ::Types::Ai::DuoChatUnavailableReasonEnum, null: true

      authorize :read_duo_chat_availability
      authorize_granular_token permissions: :read_duo_chat_availability,
        boundaries: [
          { boundary_argument: :project_id, boundary_type: :project },
          { boundary_argument: :group_id, boundary_type: :group },
          { boundary: :user, boundary_type: :user }
        ]

      description 'Reason GitLab Duo Chat is unavailable to the current user in a project or group. ' \
        'Returns `NONE` when no reason applies, and null when the caller is not allowed to read it.'

      argument :project_id,
        ::Types::GlobalIDType[::Project],
        required: false,
        description: 'Global ID of the project the user wants to use GitLab Duo Chat in.'

      argument :group_id,
        ::Types::GlobalIDType[::Group],
        required: false,
        description: 'Global ID of the group the user wants to use GitLab Duo Chat in.'

      validates mutually_exclusive: [:project_id, :group_id]

      def self.authorization_scopes
        super + [:ai_features, :ai_workflows]
      end

      def resolve(project_id: nil, group_id: nil)
        return unless current_user

        project = authorized_find!(id: project_id) if project_id
        group = authorized_find!(id: group_id) if group_id

        reason = ::DuoChatPanel::UnavailableReason.new(user: current_user, project: project, group: group).execute

        (reason || :none).to_s
      rescue ::Gitlab::Graphql::Errors::ResourceNotAvailable
        # A fine-grained token without the permission on an existing project or group gets null
        # before this resolver runs. A missing or unreadable one must look the same to it.
        raise unless context[:access_token].try(:granular?)

        nil
      end
    end
  end
end
