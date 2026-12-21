# frozen_string_literal: true

module Resolvers
  module SecretsManagement
    class ProjectSecretsResolver < BaseResolver
      include Gitlab::Graphql::Authorize::AuthorizeResource
      include ResolvesProject
      include ::SecretsManagement::ResolverErrorHandling
      include ::SecretsManagement::PaginatesSecrets

      type [::Types::SecretsManagement::ProjectSecretType], null: true
      extras [:lookahead]

      argument :project_path, GraphQL::Types::ID,
        required: true,
        description: 'Project the secrets belong to.'

      authorize :read_project_secrets

      def resolve(lookahead:, project_path:, **arguments)
        project = authorized_find!(project_path: project_path)
        backward = backward_pagination?(arguments)

        unless backward
          limit = page_size(arguments[:first])
          return empty_page if limit <= 0

          after = decode_cursor(arguments[:after])
        end

        result = ::SecretsManagement::ProjectSecrets::ListService.new(
          project,
          current_user
        ).execute(include_rotation_info: include_rotation_info?(lookahead), limit: limit, after: after)

        raise_resource_not_available_error!(result.message) unless result.success?

        secrets = result.payload[:secrets]
        return backward_page(secrets, arguments) if backward

        paginated_secrets(secrets, has_next_page: result.payload[:has_next_page], has_previous_page: after.present?)
      end

      private

      def include_rotation_info?(lookahead)
        lookahead.selection(:nodes).selects?(:rotation_info) ||
          lookahead.selection(:edges).selection(:node).selects?(:rotation_info)
      end

      def find_object(project_path:)
        resolve_project(full_path: project_path)
      end
    end
  end
end
