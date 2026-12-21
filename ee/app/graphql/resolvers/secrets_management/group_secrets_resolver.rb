# frozen_string_literal: true

module Resolvers
  module SecretsManagement
    class GroupSecretsResolver < BaseResolver
      include Gitlab::Graphql::Authorize::AuthorizeResource
      include ResolvesGroup
      include ::SecretsManagement::ResolverErrorHandling
      include ::SecretsManagement::PaginatesSecrets

      type [::Types::SecretsManagement::GroupSecretType], null: true
      extras [:lookahead]

      argument :group_path, GraphQL::Types::ID,
        required: true,
        description: 'Group the secrets belong to.'

      authorize :read_secret

      def resolve(lookahead:, group_path:, **arguments)
        group = authorized_find!(group_path: group_path)
        backward = backward_pagination?(arguments)

        unless backward
          limit = page_size(arguments[:first])
          return empty_page if limit <= 0

          after = decode_cursor(arguments[:after])
        end

        result = ::SecretsManagement::GroupSecrets::ListService.new(
          group,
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

      def find_object(group_path:)
        resolve_group(full_path: group_path)
      end
    end
  end
end
