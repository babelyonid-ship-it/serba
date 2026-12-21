# frozen_string_literal: true

class MembersFinder
  include Members::RoleParser

  RELATIONS = %i[direct inherited descendants invited_groups shared_into_ancestors].freeze
  DEFAULT_RELATIONS = %i[direct inherited].freeze

  # Params can be any of the following:
  #   sort:       string
  #   search:     string
  #   user_types: [string]
  attr_reader :params

  def initialize(project, current_user, params: {})
    @project = project
    @group = project.group
    @current_user = current_user
    @params = params
  end

  # @param include_relations [Array<Symbol>] membership relations to include
  # @param resolve_effective_access_level [Boolean] only affects `include_relations: [:direct]`.
  #   Direct-only results report the access level stored on each membership unless this is true,
  #   in which case they report the enforced level from project_authorizations. All other
  #   relation combinations always report the enforced level.
  def execute(include_relations: DEFAULT_RELATIONS, resolve_effective_access_level: false)
    members = find_members(include_relations, resolve_effective_access_level: resolve_effective_access_level)

    filter_members(members)
  end

  def can?(...)
    Ability.allowed?(...)
  end

  private

  attr_reader :project, :current_user, :group

  def find_members(include_relations, resolve_effective_access_level: false)
    project_members = project.namespace_members

    if params[:active_without_invites_and_requests].present?
      project_members = project_members.active_without_invites_and_requests
    else
      project_members = project_members.non_invite unless can?(current_user, :admin_project, project)
    end

    if include_relations == [:direct]
      return project_members unless resolve_effective_access_level

      return direct_members_with_effective_access_level(project_members)
    end

    union_members = group_union_members(include_relations)
    union_members << project_members.select(Member.column_names) if include_relations.include?(:direct)

    return project_members unless union_members.any?

    distinct_union_of_members(union_members)
  end

  def filter_members(members)
    members = members.search(params[:search]) if params[:search].present?
    members = members.sort_by_attribute(params[:sort]) if params[:sort].present?
    members = members.owners_and_maintainers if params[:owners_and_maintainers].present?
    members = members.by_access_level(params[:access_levels]) if params[:access_levels].present?
    members = members.by_user_types(params[:user_types]) if params[:user_types].present?
    members = members.including_user_ids(params[:ids]) if params[:ids].present?
    filter_by_max_role(members)
  end

  def filter_by_max_role(members)
    max_role = get_access_level(params[:max_role])
    return members unless max_role&.in?(Gitlab::Access.all_values)

    members.all_by_access_level(max_role).with_static_role
  end

  def group_union_members(include_relations)
    [].tap do |members|
      members << direct_group_members(include_relations).select(Member.column_names) if group
      members << project_invited_groups if include_relations.include?(:invited_groups)
    end
  end

  def direct_group_members(include_relations)
    requested_relations = [:inherited, :direct]
    requested_relations << :descendants if include_relations.include?(:descendants)
    requested_relations << :shared_from_groups if include_relations.include?(:shared_into_ancestors)

    GroupMembersFinder.new(group, current_user) # rubocop: disable CodeReuse/Finder
                      .execute(include_relations: requested_relations)
                      .non_invite
                      .non_minimal_access
  end

  def project_invited_groups
    invited_groups_including_ancestors = project.invited_groups.self_and_ancestors
    unless project.member?(current_user)
      invited_groups_including_ancestors = invited_groups_including_ancestors.public_or_visible_to_user(current_user)
    end

    invited_groups_ids_including_ancestors = invited_groups_including_ancestors.select(:id)
    # Exclude access requests to prevent DISTINCT ON from non-deterministically
    # picking request records over valid memberships in the union query.
    # This matches the filtering behavior of direct_group_members via GroupMembersFinder.
    invited_group_members = GroupMember
      .non_minimal_access
      .non_request

    if project.share_with_group_enabled?
      return invited_group_members
        .joins(invited_group_link_caps_join(invited_groups_ids_including_ancestors)) # rubocop: disable CodeReuse/ActiveRecord -- the join is built from raw SQL specific to this query
        .select(member_columns_for_invited_members)
    end

    # Return no access for invited group members when project sharing with group is disabled
    invited_group_members.with_source_id(invited_groups_ids_including_ancestors).coerce_to_no_access
  end

  # The early return in #find_members skips the COALESCE in #member_columns, so a direct membership reports the
  # level stored on it rather than the level that applies. Callers that display a role opt in here.
  # The DISTINCT ON is a no-op for this one-element union, since a source holds one row per user or invite.
  def direct_members_with_effective_access_level(project_members)
    distinct_union_of_members([project_members.select(Member.column_names)])
  end

  def distinct_union_of_members(union_members)
    union = Gitlab::SQL::Union.new(union_members, remove_duplicates: false) # rubocop: disable Gitlab/Union
    sql = distinct_on(union)

    # enumerate the columns here since we are enumerating them in the union and want to be immune to
    # column caching issues when adding/removing columns
    if Feature.enabled?(:members_finder_union_sql_literal, project)
      Member.select(*Member.column_names)
            .preload(:user).from(Arel.sql("(#{sql}) AS #{Member.table_name}")) # rubocop: disable CodeReuse/ActiveRecord -- TODO: Usage of `from` forces us to use this.
    else
      Member.select(*Member.column_names)
            .preload(:user).from([Arel.sql("(#{sql}) AS #{Member.table_name}")]) # rubocop: disable CodeReuse/ActiveRecord -- TODO: Usage of `from` forces us to use this.
    end
  end

  def distinct_on(union)
    # We're interested in a list of members without duplicates by user_id.
    # We prefer project members over group members (type CASE), then active rows
    # over awaiting ones (state ASC: STATE_ACTIVE=0 < STATE_AWAITING=1), then the
    # row with the highest access_level, then a stable id tie-break.
    <<~SQL
          SELECT DISTINCT ON (user_id, invite_email) #{member_columns}
          FROM (#{union.to_sql}) AS #{member_union_table}
          LEFT JOIN project_authorizations on project_authorizations.user_id = member_union.user_id
               AND
               project_authorizations.project_id = #{project.id}
          ORDER BY user_id,
            invite_email,
            CASE
              WHEN type = 'ProjectMember' THEN 1
              WHEN type = 'GroupMember' THEN 2
              ELSE 3
            END,
            #{member_union_table}.state ASC,
            #{member_union_table}.access_level DESC,
            #{member_union_table}.id ASC
    SQL
  end

  def member_union_table
    'member_union'
  end

  def project_authorization_table
    ProjectAuthorization.table_name
  end

  def member_columns
    Member.column_names.map do |column_name|
      # fallback to members.access_level when project_authorizations.access_level is missing
      if column_name == 'access_level'
        next "COALESCE(#{project_authorization_table}.access_level, #{member_union_table}.access_level) access_level"
      end

      "#{member_union_table}.#{column_name}"
    end.join(',')
  end

  def member_columns_for_invited_members
    Member.column_names.map do |column_name|
      case column_name
      when 'access_level'
        Arel::Nodes::As.new(
          Arel::Nodes::NamedFunction.new('LEAST', [
            Arel::Table.new(:link_caps)[:group_access],
            Member.arel_table[:access_level]
          ]),
          Arel::Nodes::SqlLiteral.new('access_level')
        )
      when 'member_role_id'
        # Remove me when group project sharing is enabled
        # https://gitlab.com/gitlab-org/gitlab/-/issues/468329
        Member.null_member_role_id_sql
      else
        column_name
      end
    end
  end

  # Highest group_access per invited group or ancestor, from the project's links to that group or its descendants.
  # A derived table rather than a per-row subquery; group_ids is filtered here (not on members) so the planner
  # checks ~100 ids instead of every member row.
  def invited_group_link_caps_join(group_ids)
    <<~SQL.squish
      INNER JOIN (
        SELECT ancestor_id AS group_id, MAX(project_group_links.group_access) AS group_access
        FROM project_group_links
        JOIN namespaces link_ns ON link_ns.id = project_group_links.group_id
        CROSS JOIN LATERAL unnest(link_ns.traversal_ids) AS ancestor_id
        WHERE project_group_links.project_id = #{project.id}
          AND ancestor_id IN (#{group_ids.to_sql})
        GROUP BY ancestor_id
      ) link_caps ON link_caps.group_id = members.source_id
    SQL
  end
end

MembersFinder.prepend_mod
