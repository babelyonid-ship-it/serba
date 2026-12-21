# frozen_string_literal: true

module Namespaces
  module Groups
    class CountsFinder
      # rubocop: disable CodeReuse/ActiveRecord, Database/AvoidUsingPluckWithoutLimit -- moved as is from Group, the groups relation is bounded by the callers
      def initialize(groups)
        @groups = groups
      end

      def descendant_groups_counts
        groups.left_joins(:children).group(:id).count(:children_namespaces)
      end

      def projects_counts
        groups.left_joins(:non_archived_projects).group(:id).count(:projects)
      end

      def group_members_counts(exclude_invites: false, limit: nil)
        members = exclude_invites ? :non_invite_group_members : :group_members

        # Count an indexed column, not the row, so the non-invite count can use an index-only scan.
        return groups.left_joins(members).group(:id).count("#{Member.table_name}.source_id") unless limit

        capped = GroupMember.non_request.non_minimal_access
        capped = capped.non_invite if exclude_invites
        capped = capped.where(GroupMember.arel_table[:source_id].eq(Group.arel_table[:id])).limit(limit + 1).select(1)

        groups.pluck(:id, Arel.sql("(SELECT COUNT(*) FROM (#{capped.to_sql}) capped)")).to_h
      end

      # rubocop: enable CodeReuse/ActiveRecord, Database/AvoidUsingPluckWithoutLimit

      private

      attr_reader :groups
    end
  end
end
