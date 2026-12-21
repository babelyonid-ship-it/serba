# frozen_string_literal: true

# GroupProjectsFinder
#
# Used to filter Projects  by set of params
#
# Arguments:
#   current_user - which user use
#   project_ids_relation: int[] - project ids to use
#   group
#   options:
#     exclude_shared: boolean
#       When true, only projects within the group are included in the result.
#     only_shared: boolean
#       When true, only projects arising from group-project shares are included in the result.
#     limit: integer
#     include_subgroups: boolean
#     include_ancestor_groups: boolean
#     keyset_page: { size: integer, direction: :asc or :desc }
#       When set, each branch of the union is filtered and limited to one page ordered by id.
#   params:
#     sort: string
#     visibility_level: int
#     tags: string[]
#     personal: boolean
#     search: string
#     non_archived: boolean
#     with_issues_enabled: boolean
#     with_merge_requests_enabled: boolean
#     min_access_level: int
#     owned: boolean
#
class GroupProjectsFinder < ProjectsFinder
  DEFAULT_PROJECTS_LIMIT = 100

  attr_reader :group, :options

  def initialize(group:, params: {}, options: {}, current_user: nil, project_ids_relation: nil)
    super(
      params: params,
      current_user: current_user,
      project_ids_relation: project_ids_relation
    )
    @group = group
    @options = options
  end

  def execute
    collection = super
    limit(collection)
  end

  private

  def filter_projects(collection)
    projects = super
    by_feature_availability(projects)
  end

  def limit(collection)
    limit = options[:limit]

    limit.present? ? collection.with_limit(limit) : collection
  end

  def init_collection
    projects =
      if only_shared?
        [shared_projects]
      elsif exclude_shared?
        within_group_branches
      else
        [*within_group_branches, shared_projects]
      end

    projects.map! do |project_relation|
      keyset_page(filter_by_visibility(project_relation))
    end

    union(projects)
  end

  # @note The union can't push ORDER BY and LIMIT into its branches, so without this each page builds
  #   and sorts the whole list. Filters run first, so the outer query can't drop rows from the page.
  def keyset_page(relation)
    page = options[:keyset_page]
    return relation unless page

    relation = by_organization(filter_projects(relation))
    relation = page[:direction] == :asc ? relation.order_id_asc : relation.order_id_desc

    relation.with_limit(page[:size])
  end

  def by_feature_availability(projects)
    projects = projects.with_issues_available_for_user(current_user) if params[:with_issues_enabled].present?
    if params[:with_merge_requests_enabled].present?
      projects = projects.with_merge_requests_available_for_user(current_user)
    end

    projects
  end

  def filter_by_visibility(relation)
    if current_user
      if owned_projects?
        relation.visible_to_user_and_access_level(current_user, Gitlab::Access::OWNER)
      elsif min_access_level?
        relation.visible_to_user_and_access_level(current_user, params[:min_access_level])
      else
        relation.public_or_visible_to_user(current_user)
      end
    else
      relation.public_only
    end
  end

  def union(items)
    if items.one?
      items.first
    elsif options[:keyset_page]
      # The union drops ORDER BY from its branches by default, but each keyset branch needs it to pick the lowest ids.
      Project.from_union(items, remove_order: false)
    else
      find_union(items, Project)
    end
  end

  def exclude_shared?
    options.fetch(:exclude_shared, false)
  end

  def owned_projects?
    params.fetch(:owned, false)
  end

  def only_shared?
    options.fetch(:only_shared, false)
  end

  # subgroups are supported only for owned projects not for shared
  def include_subgroups?
    options.fetch(:include_subgroups, false)
  end

  # ancestor groups are supported only for owned projects not for shared
  def include_ancestor_groups?
    options.fetch(:include_ancestor_groups, false)
  end

  # @note Keyset pages limit each branch, so the subgroup and ancestor branches stay separate instead of being
  #   unioned first, which would read the whole group before the limit.
  def within_group_branches
    options[:keyset_page] ? group_branches : [projects_within_group]
  end

  def projects_within_group
    return group.projects unless include_subgroups? || include_ancestor_groups?

    Project.from_union(group_branches)
  end

  def group_branches
    return [group.projects] unless include_subgroups? || include_ancestor_groups?

    branches = []
    branches << group_and_subgroup_projects if include_subgroups?
    branches << Project.for_group_and_its_ancestor_groups(group) if include_ancestor_groups?
    branches
  end

  # @note Keyset pages use the descendants cache, because walking every subgroup to find the lowest project ids
  #   takes minutes on very large groups.
  def group_and_subgroup_projects
    if options[:keyset_page] && Namespaces::Descendants.for_namespace(group).calculated.exists?
      Project.for_group_and_its_subgroups_from_cache(group)
    else
      Project.for_group_and_its_subgroups(group)
    end
  end

  def shared_projects
    group.shared_projects
  end
end

GroupProjectsFinder.prepend_mod_with('GroupProjectsFinder')
