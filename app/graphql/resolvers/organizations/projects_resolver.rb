# frozen_string_literal: true

module Resolvers
  module Organizations
    class ProjectsResolver < Resolvers::ProjectsResolver
      include Gitlab::Graphql::Authorize::AuthorizeResource

      type Types::ProjectType.connection_type, null: true

      authorize :read_project

      argument :include_linked_group, GraphQL::Types::Boolean,
        required: false,
        default_value: false,
        replace_null_with_default: true,
        experiment: { milestone: '19.7' },
        description: 'Include projects in the group tree linked to the organization.'

      private

      alias_method :organization, :object

      def finder_class
        ::Organizations::ProjectsFinder
      end

      def finder_params(args)
        super.merge(organization: organization, include_linked_group: args[:include_linked_group])
      end
    end
  end
end
