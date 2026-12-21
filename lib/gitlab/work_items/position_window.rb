# frozen_string_literal: true

module Gitlab
  module WorkItems
    # Finds the ids of the next page of a Manual sort list by walking a positions index in fixed windows and
    # checking each position against the list's filters.
    #
    # @note The planner cannot estimate how many items match a list's filters, so it may read every match and sort
    #   them. A window costs the same whatever the filters. When a window finds no matches, or matches are too rare
    #   to fill the page within the window budget, page_ids returns nil and the caller runs the list query unchanged.
    #   The walk reads only positioned items. Items without a position sort last, so the list query serves them too.
    # rubocop: disable CodeReuse/ActiveRecord -- Builds queries over the caller's relation, like the keyset paginator.
    class PositionWindow
      WINDOW_SIZE = 2_000
      MAX_WINDOWS = 5
      LIST_CURSOR_POSITION = 'work_item_position_relative_position'

      def initialize(relation, positions:, after:, limit:)
        @relation = relation
        @positions = positions
        @after = after && [after[LIST_CURSOR_POSITION], after['id']]
        @limit = limit
      end

      def page_ids
        return if after && after[0].nil?

        ids = []
        boundary = after

        MAX_WINDOWS.times do
          matches = matches_in_window(boundary, limit - ids.size)
          return if matches.empty?

          ids.concat(matches)
          return ids if ids.size >= limit

          boundary = window_end(boundary)
          return unless boundary
        end

        nil
      end

      private

      attr_reader :relation, :positions, :limit, :after

      def matches_in_window(boundary, count)
        lookup = relation
          .unscope(:order, :select, :limit, :offset)
          .where(::Issue.arel_table[:id].eq(Arel.sql('"position_window"."work_item_id"')))
          .select(:id)
          .limit(1)

        relation.connection.select_values(<<~SQL)
          SELECT "position_window"."work_item_id"
          FROM (#{window(boundary).select(:work_item_id, :relative_position).limit(WINDOW_SIZE).to_sql}) "position_window"
          CROSS JOIN LATERAL (#{lookup.to_sql}) "matched"
          ORDER BY "position_window"."relative_position" ASC NULLS LAST, "position_window"."work_item_id" ASC
          LIMIT #{Integer(count)}
        SQL
      end

      # @note Nil when the window reaches the end of the positioned items.
      def window_end(boundary)
        window(boundary).offset(WINDOW_SIZE - 1).limit(1).pick(:relative_position, :work_item_id)
      end

      # @note Written so a `(<namespace column>, relative_position)` index serves the range.
      def window(boundary)
        table = ::WorkItems::Position.arel_table
        scope = ::WorkItems::Position.where(positions)
        position, work_item_id = boundary

        scope =
          if boundary.nil?
            scope.where.not(relative_position: nil)
          else
            scope
              .where(table[:relative_position].gteq(position))
              .where(table[:relative_position].gt(position).or(table[:work_item_id].gt(work_item_id)))
          end

        scope.order(table[:relative_position].asc, table[:work_item_id].asc)
      end
    end
    # rubocop: enable CodeReuse/ActiveRecord
  end
end
