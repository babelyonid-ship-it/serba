# frozen_string_literal: true

module Preloaders
  # This class preloads the max access level (role) for the user within the given groups and
  # stores the values in requests store.
  class UserMaxAccessLevelInGroupsPreloader
    def initialize(groups, user)
      @groups = groups
      @user = user
    end

    def execute
      return unless @user
      return if @groups.blank?

      preload_with_traversal_ids
    end

    private

    def preload_with_traversal_ids
      max_access_levels = filter_by_hierarchy? ? max_access_levels_in_hierarchies : max_access_levels_from_all_memberships

      @groups.each do |group|
        max_access_level = max_access_levels[group.id] || Gitlab::Access::NO_ACCESS
        group.merge_value_to_request_store(User, @user.id, max_access_level)
      end
    end

    def max_access_levels_from_all_memberships
      # Diagrammatic representation of this step:
      # https://gitlab.com/gitlab-org/gitlab/-/merge_requests/111157#note_1271550140
      GroupMember.from_union(all_memberships)
        .joins("INNER JOIN (#{traversal_join_sql}) as hierarchy ON members.source_id = hierarchy.traversal_id")
        .group('hierarchy.id')
        .maximum(:access_level)
    end

    # @note Both branches join one materialized hierarchy; inline, the planner reran it for every row.
    def max_access_levels_in_hierarchies
      hierarchy = Gitlab::SQL::CTE.new(:hierarchy, hierarchy_traversal_ids)

      Member.with(hierarchy.to_arel)
        .from_union(access_levels_in_hierarchies, remove_duplicates: false, alias_as: 'levels')
        .group('levels.id')
        .maximum('levels.access_level')
    end

    def access_levels_in_hierarchies
      shared_access_level = smallest_value_arel(
        [GroupGroupLink.arel_table[:group_access], GroupMember.arel_table[:access_level]], 'access_level'
      )

      [
        direct_memberships
          .joins('INNER JOIN hierarchy ON members.source_id = hierarchy.traversal_id')
          .select('hierarchy.id', 'members.access_level'),
        direct_memberships_in_groups_that_have_been_shared_with_other_groups
          .joins('INNER JOIN hierarchy ON group_group_links.shared_group_id = hierarchy.traversal_id')
          .select('hierarchy.id', shared_access_level)
      ]
    end

    def all_memberships
      [
        direct_memberships.select(*GroupMember.cached_column_list),
        memberships_from_group_shares
      ]
    end

    def direct_memberships
      GroupMember.active_without_invites_and_requests.where(user: @user)
    end

    def memberships_from_group_shares
      alter_direct_memberships_to_make_it_act_like_memberships_in_shared_groups
    end

    def alter_direct_memberships_to_make_it_act_like_memberships_in_shared_groups
      group_group_link_table = GroupGroupLink.arel_table
      group_member_table = GroupMember.arel_table

      altered_columns = GroupMember.column_names.map do |column_name|
        case column_name
        when 'access_level'
          # Consider the limiting effect of group share's access level
          smallest_value_arel([group_group_link_table[:group_access], group_member_table[:access_level]], 'access_level')
        when 'source_id'
          # Alter the `source_id` of the `Member` record that is currently pointing to the `shared_with_group`
          # such that this record would now behave like a `Member` record of this user pointing to the `shared_group` group.
          Arel::Nodes::As.new(group_group_link_table[:shared_group_id], Arel::Nodes::SqlLiteral.new('source_id'))
        else
          group_member_table[column_name]
        end
      end

      direct_memberships_in_groups_that_have_been_shared_with_other_groups.select(*altered_columns)
    end

    def direct_memberships_in_groups_that_have_been_shared_with_other_groups
      direct_memberships.joins(
        "INNER JOIN group_group_links ON members.source_id = group_group_links.shared_with_group_id"
      )
    end

    def smallest_value_arel(args, column_alias)
      Arel::Nodes::As.new(
        Arel::Nodes::NamedFunction.new('LEAST', args),
        Arel::Nodes::SqlLiteral.new(column_alias))
    end

    def filter_by_hierarchy?
      Feature.enabled?(:preload_group_access_levels_by_hierarchy, @user, type: :gitlab_com_derisk)
    end

    def traversal_join_sql
      hierarchy_traversal_ids.to_sql
    end

    def hierarchy_traversal_ids
      Namespace.select('id, unnest(traversal_ids) as traversal_id').where(id: @groups.map(&:id))
    end
  end
end
