# frozen_string_literal: true

module Resolvers
  module WorkItems
    class LinkedItemsResolver < BaseResolver
      prepend ::WorkItems::LookAheadPreloads

      argument :filter, ::Types::WorkItems::RelatedLinkTypeEnum,
        required: false,
        description: "Filter by link type. " \
          "Supported values: #{Types::WorkItems::RelatedLinkTypeEnum.values.keys.to_sentence}. " \
          'Returns all types if omitted.'

      type ::Types::WorkItems::LinkedItemType.connection_type, null: true

      def resolve_with_lookahead(**args)
        bulk_load_linked_items(args[:filter])
      end

      private

      def work_item
        object.is_a?(Issue) ? WorkItem.find_by_id(object.id) : object.work_item
      end
      strong_memoize_attr :work_item

      def node_selection(selection = lookahead)
        super.selection(:work_item)
      end

      def bulk_load_linked_items(link_type)
        # Calculate the current nesting level of linked items in the context path
        nesting_level = context[:current_path].count('linkedItems')
        batch_key = "linked_items_level_#{nesting_level}"

        BatchLoader::GraphQL.for(work_item.id).batch(key: batch_key, cache: false) do |item_ids, loader, _args|
          preloads = [:author, { project: [:route, { namespace: :route }] }]
          linked_items = apply_lookahead(WorkItem.linked_items_for(item_ids, preload: preloads, link_type: link_type))
          grouped_by_source = linked_items_grouped_by_source(linked_items, item_ids)

          # Assign the grouped items to each work item ID in the batch loader
          item_ids.each do |id|
            loader.call(id, grouped_by_source[id] || [])
          end
        end
      end

      def linked_items_grouped_by_source(linked_items, item_ids)
        items = linked_items.to_a
        items_to_authorize = items.reject { |item| same_public_visibility_as_source?(item) }
        preload_authorization_associations(items_to_authorize)

        DeclarativePolicy.user_scope do
          items.each_with_object({}) do |item, result|
            target_id = linked_target_id(item)
            next unless item_ids.include?(target_id) && can_read_linked_item?(item)

            result[target_id] ||= []
            result[target_id] << item
          end
        end
      end

      def preload_authorization_associations(items)
        return if items.size <= 1

        ActiveRecord::Associations::Preloader.new(
          records: items.filter_map(&:project),
          associations: [:namespace, :organization]
        ).call
        Ability.preload_for_batch_checks(current_user, items)
        ActiveRecord::Associations::Preloader.new(
          records: items,
          associations: { namespace: [:route, { parent: :route }] }
        ).call

        ::Namespaces::Preloaders::NamespaceRootAncestorPreloader.new(items.filter_map(&:namespace)).execute
      end

      def linked_target_id(item)
        [item.issue_link_source_id, item.issue_link_target_id].find { |id| id != item.id }
      end

      def can_read_linked_item?(item)
        return true if same_public_visibility_as_source?(item)

        Ability.allowed?(current_user, :read_work_item, item)
      end

      def same_public_visibility_as_source?(item)
        !item.confidential? &&
          !item.hidden? &&
          work_item.work_item_type_id == item.work_item_type_id &&
          work_item.resource_parent == item.resource_parent
      end
    end
  end
end
