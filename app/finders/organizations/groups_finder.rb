# frozen_string_literal: true

# Same as `GroupsFinder` with the `organization` param, except it includes the tree of the
# organization's linked group, and for the default organization it never adds public groups,
# only the user's authorized groups and their ancestors.

module Organizations
  class GroupsFinder < GroupsFinder
    def execute
      groups = find_union(filtered_groups, Group)
      groups = groups.not_deletion_in_progress

      unless default_organization?
        # Materialized for a linked group tree: inlined, the planner walks the name index and filters the
        # whole tree for every page.
        cte = Gitlab::SQL::CTE.new(:filtered_groups_cte, groups, materialized: linked_group_applies?)
        groups = Group.with(cte.to_arel).from(cte.alias_to(Group.arel_table)) # rubocop: disable CodeReuse/ActiveRecord -- CTE use
      end

      sort(groups).with_route
    end

    private

    def default_organization?
      params[:organization]&.default? == true
    end

    def linked_group_applies?
      params[:organization].present? && ::Organizations::LinkedGroup.group_id_linked_to(params[:organization]).present?
    end

    def by_organization(groups)
      return super unless params[:organization]

      groups.in_organization_or_linked_group(params[:organization])
    end

    def filtered_groups
      return super unless default_organization?
      return filter_each(owned_groups) if params[:owned]

      groups = [authorized_groups, Group.none].compact

      filter_each(*groups)
    end
  end
end
