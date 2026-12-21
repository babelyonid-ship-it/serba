# frozen_string_literal: true

module Types
  module SecurityOrchestration
    # rubocop: disable Graphql/AuthorizeTypes
    class ApprovalGroupType < BaseObject
      # rubocop: enable Graphql/AuthorizeTypes
      graphql_name 'PolicyApprovalGroup'

      authorize []

      authorize_granular_token parent_authorizes: :read_security_policy

      field :id, GraphQL::Types::ID,
        null: false,
        description: 'ID of the namespace.'

      field :full_path, GraphQL::Types::ID,
        null: false,
        description: 'Full path of the namespace.'

      field :web_path,
        type: GraphQL::Types::String,
        null: false,
        description: 'Web path of the group.',
        feature_category: :security_policy_management

      field :web_url, # rubocop:disable GraphQL/ExtractType -- web_url and web_path are distinct (absolute URL vs. relative path)
        type: GraphQL::Types::String,
        null: false,
        description: 'Web URL of the group.'

      field :avatar_url,
        type: GraphQL::Types::String,
        null: true,
        description: 'Avatar URL of the group.'

      def web_path
        object.web_url(only_path: true)
      end
    end
  end
end
