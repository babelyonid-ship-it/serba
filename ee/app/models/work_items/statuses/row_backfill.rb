# frozen_string_literal: true

module WorkItems
  module Statuses
    # With the single column filter on, status filters only return types whose rows are all backfilled,
    # so they never need the missing-row branches. A type shows up in status filters once it's added here.
    module RowBackfill
      BACKFILLED_BASE_TYPES = %w[issue task epic ticket].freeze

      # @note Returns the ids stored in `work_item_type_id`: a converted custom type stores its system-defined id.
      def self.backfilled_type_ids(namespace)
        ::WorkItems::TypesFramework::Provider.new(namespace)
          .by_base_types(BACKFILLED_BASE_TYPES)
          .map(&:persistable_id)
          .uniq
      end

      def self.enabled_for?(namespace)
        root_namespace = namespace&.root_ancestor
        return false unless root_namespace

        ::Feature.enabled?(:work_item_status_single_column_filter, root_namespace, type: :gitlab_com_derisk)
      end
    end
  end
end
