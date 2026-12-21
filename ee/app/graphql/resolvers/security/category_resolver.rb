# frozen_string_literal: true

module Resolvers
  module Security
    class CategoryResolver < BaseResolver
      include Gitlab::Graphql::Authorize::AuthorizeResource

      type Types::Security::CategoryType.connection_type, null: true

      authorize :read_security_attribute

      description 'Resolves security categories for a group or project.'

      alias_method :container, :object

      def resolve
        return unless authorized_resource?(object)

        root_id = root_namespace_id
        return [] unless root_id

        BatchLoader::GraphQL.for(root_id).batch do |root_ids, loader|
          categories = ::Security::Category.by_namespace(root_ids).preload_not_deleted_attributes
            .order_by_id.group_by(&:namespace_id)

          root_ids.each { |id| loader.call(id, categories[id] || default_categories(id)) }
        end
      end

      private

      def root_namespace_id
        namespace = container.is_a?(::Project) ? container.namespace : container
        # Only a top-level group can own categories; a personal project has none.
        namespace.traversal_ids.first unless namespace.user_namespace?
      end

      def default_categories(root_id)
        ::Security::DefaultCategoriesHelper.default_categories.tap do |categories|
          # Set the namespace_id for each category and its attributes
          categories.each do |category|
            category.namespace_id = root_id
            category.security_attributes.each do |attribute|
              attribute.namespace_id = root_id
            end
          end
        end
      end
    end
  end
end
