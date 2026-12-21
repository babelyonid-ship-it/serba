# frozen_string_literal: true

module OauthApplicationsHelper
  PICKER_NAMESPACE_ACCESS_LEVELS = [
    Authz::GranularScope::Access::ALL_MEMBERSHIPS,
    Authz::GranularScope::Access::SELECTED_MEMBERSHIPS
  ].freeze

  # Returns the displayable scope string for a row in the Authorized
  # Applications table, which can be either an OauthAccessToken (#scopes
  # is a Doorkeeper::OAuth::Scopes) or an Authn::OauthConsent (#granted_scopes
  # is an Array).
  def authorized_record_scopes(record)
    return record.granted_scopes.join(' ') if record.respond_to?(:granted_scopes)

    record.scopes.to_s
  end

  def granular_scopes_for_display(scopes)
    scopes.sort_by do |scope|
      [Authz::GranularScope.accesses.fetch(scope.access), scope.namespace&.full_path.to_s]
    end
  end

  # Any signed-in user can open an application's consent screen, so it must not reveal private paths
  def granular_scopes_visible_to(user, scopes)
    namespaces = scopes.filter_map { |scope| scope.namespace if scope.selected_memberships? }.uniq
    return scopes if namespaces.empty?

    project_namespaces, groups = namespaces.partition(&:project_namespace?)
    # Group.public_or_visible_to_user and the max access preloader both read every membership the user has,
    # which takes minutes for some users. The policy only reads the declared group's own hierarchy.
    visible_ids = groups.select { |group| Ability.allowed?(user, :read_group, group) }.map(&:id) +
      Authz::GranularScope.project_namespace_ids_visible_to(user, project_namespaces)

    scopes.select do |scope|
      !scope.selected_memberships? || scope.namespace.nil? || visible_ids.include?(scope.namespace_id)
    end
  end

  # @note One visibility check covers every grant, so the page's queries do not grow with the number of applications
  def visible_granted_scopes(user, consent_grants)
    visible = granular_scopes_visible_to(user, consent_grants.flat_map(&:granular_scopes)).to_set

    consent_grants.to_h do |grant|
      scopes, hidden_scopes = grant.granular_scopes.partition { |scope| visible.include?(scope) }

      [grant.application_id, { scopes: scopes, hidden_scopes: hidden_scopes }]
    end
  end

  def granular_scope_access_text(scope)
    case scope.access.to_sym
    when Authz::GranularScope::Access::ALL_MEMBERSHIPS
      s_('AccessTokens|All groups and projects I have access to, including future ones')
    when Authz::GranularScope::Access::SELECTED_MEMBERSHIPS
      s_('AccessTokens|Only specific groups or projects I have access to')
    when Authz::GranularScope::Access::USER
      s_('AccessTokens|User permissions')
    when Authz::GranularScope::Access::INSTANCE
      s_('AccessTokens|Global permissions')
    else
      # A blank heading would hide what the scope reaches, so fail until the level has a label
      raise ArgumentError, "Unsupported granular scope access: #{scope.access}"
    end
  end

  def granular_scope_namespace_label(namespace)
    namespace.project_namespace? ? _('Project') : _('Group')
  end

  def granular_permissions_by_category(permissions)
    definitions = permissions.filter_map { |name| Authz::PermissionGroups::Assignable.get(name) }

    categories = definitions.group_by(&:category).values.map do |in_category|
      { name: in_category.first.category_name, resources: granular_permission_resources(in_category) }
    end

    categories.sort_by { |category| [category[:name].downcase, category[:name]] }
  end

  # @note A scope keeps a permission's name after its definition is removed
  def granular_permissions_without_definition(permissions)
    permissions.reject { |name| Authz::PermissionGroups::Assignable.defined?(name) }.sort
  end

  # @note A nil scope_inputs means the form was not submitted, so the application's declared set fills it.
  #   Only a group or user owner gets a picker
  def oauth_application_granular_scopes_picker_data(owner, scope_inputs, application = nil)
    return unless Feature.enabled?(:granular_oauth_tokens, current_user)
    return unless owner.is_a?(Group) || owner.is_a?(User)

    data = {
      allowed_access_levels: allowed_access_levels_for_picker(owner),
      initial_scopes: Gitlab::Json.dump(initial_granular_scopes_for_picker(owner, scope_inputs, application))
    }
    data.merge!(group_full_path: owner.full_path, group_name: owner.name) if owner.is_a?(Group)
    data.merge!(declared_set_picker_data(scope_inputs, application))
  end

  # @note Any group or project resolves, because an instance application has no owner to bound it
  def instance_oauth_application_granular_scopes_picker_data(scope_inputs, application)
    return unless Feature.enabled?(:granular_oauth_tokens, current_user)
    # DeclareService refuses a set for a self-registered application
    return if application.self_registered?

    {
      allowed_access_levels: Gitlab::Json.dump(
        Authz::GranularScopes::InstanceBoundaryRule::ALLOWED_ACCESS.map { |access| access.to_s.upcase }
      ),
      instance_wide: 'true',
      initial_scopes: Gitlab::Json.dump(initial_granular_scopes_for_picker(nil, scope_inputs, application)),
      **declared_set_picker_data(scope_inputs, application)
    }
  end

  # Only a consent for an application on another cell carries one.
  def authorized_record_remote_application(record)
    record.remote_application if record.respond_to?(:remote_application)
  end

  def remote_oauth_application_description(application)
    return s_('AuthorizedApplication|Application details are temporarily unavailable.') if application.placeholder?

    oauth_application_added_description(
      owner_label: application.owner_label, created_at: application.created_at, dynamic: application.dynamic?
    )
  end

  # Shared with the IAM consent screen. IAM always sends created_at, but a
  # missing one must not take the whole page down.
  def oauth_application_added_description(owner_label:, created_at:, dynamic:)
    return if created_at.nil?

    created_date = time_ago_in_words(created_at)

    if dynamic
      safe_format(_('An anonymous service added this dynamically created OAuth application %{created_date} ago.'),
        created_date: created_date)
    elsif owner_label.present?
      safe_format(_('%{owner} added this OAuth application %{created_date} ago.'),
        owner: owner_label, created_date: created_date)
    else
      safe_format(_('An administrator added this OAuth application %{created_date} ago.'), created_date: created_date)
    end
  end

  private

  def granular_permission_resources(definitions)
    resources = definitions.group_by(&:resource).values.map do |in_resource|
      { name: in_resource.first.resource_name, actions: in_resource.map(&:action).sort.map(&:humanize) }
    end

    resources.sort_by { |resource| [resource[:name].downcase, resource[:name]] }
  end

  def initial_granular_scopes_for_picker(owner, scope_inputs, application)
    return granular_scopes_for_picker(owner, scope_inputs) unless scope_inputs.nil?
    return [] unless application&.persisted?

    declared_granular_scopes_for_picker(owner, application)
  end

  # @note A refused save re-renders whatever was posted, so this stops at the most the declare service accepts
  def granular_scopes_for_picker(owner, inputs)
    remaining = Authz::OauthApplicationGranularScopes::DeclareService::MAX_RESOURCES

    Array(inputs).map do |input|
      group_ids = Array(input[:group_ids]).first(remaining)
      remaining -= group_ids.size
      project_ids = Array(input[:project_ids]).first(remaining)
      remaining -= project_ids.size
      namespaces = []

      if group_ids.present?
        namespaces += picker_namespaces(picker_records(owner, picker_groups(owner).id_in(group_ids)), 'Group')
      end

      if project_ids.present?
        namespaces += picker_namespaces(picker_records(owner, picker_projects(owner).id_in(project_ids)), 'Project')
      end

      { access: input[:access].to_s.upcase, permissions: Array(input[:permissions]), namespaces: namespaces }
    end
  end

  # @note The picker holds one permission list for all groups and projects, so the selected_memberships
  #   scopes merge into one entry, as duplicating a fine-grained token does
  def declared_granular_scopes_for_picker(owner, application)
    application.granular_scopes.group_by(&:access).filter_map do |access, scopes|
      selected, other = scopes.partition(&:selected_memberships?)
      groups, projects = declared_picker_records(owner, selected.filter_map(&:namespace_id))
      inside_ids = groups.map(&:id) + projects.map(&:project_namespace_id)
      # Saving drops a namespace the owner can no longer use as a boundary, so its permissions must not move
      # to the others
      kept = other + selected.select { |scope| scope.namespace_id.nil? || inside_ids.include?(scope.namespace_id) }
      next if kept.empty?

      { access: access.upcase, permissions: kept.flat_map(&:permissions).uniq,
        namespaces: picker_namespaces(groups, 'Group') + picker_namespaces(projects, 'Project') }
    end
  end

  def declared_picker_records(owner, namespace_ids)
    return [[], []] if namespace_ids.empty?

    [picker_records(owner, picker_groups(owner).id_in(namespace_ids)),
      picker_records(owner, picker_projects(owner).by_project_namespace(namespace_ids))]
  end

  def declared_set_picker_data(scope_inputs, application)
    return {} unless scope_inputs.nil? && application&.persisted? && application.granular?

    { keeps_declared_set: 'true',
      declared_set_unrepresentable: (!granular_scopes_fit_picker?(application.granular_scopes)).to_s }
  end

  # @note The picker keeps one group and project access level, and one permission list for each level
  def granular_scopes_fit_picker?(scopes)
    by_access = scopes.group_by { |scope| scope.access.to_sym }

    (by_access.keys & PICKER_NAMESPACE_ACCESS_LEVELS).size <= 1 &&
      by_access.values.all? { |in_access| in_access.map { |scope| scope.permissions.sort }.uniq.one? }
  end

  def allowed_access_levels_for_picker(owner)
    levels =
      if owner.is_a?(Group)
        Authz::GranularScopes::GroupBoundaryRule::ALLOWED_ACCESS
      else
        rule = Authz::GranularScopes::UserApplicationBoundaryRule.new(owner)
        Authz::GranularScope::Access::LEVELS.keys.select { |access| rule.allowed_access?(access) }
      end

    Gitlab::Json.dump(levels.map { |access| access.to_s.upcase })
  end

  def picker_groups(owner)
    owner.is_a?(Group) ? owner.self_and_descendants : Group.all
  end

  def picker_projects(owner)
    owner.is_a?(Group) ? Project.in_namespace(owner.self_and_descendant_ids) : Project.all
  end

  # @note Limited to what the owner may use as a boundary: posted IDs are untrusted, and a declared group or
  #   project can leave the owning group or the user's reach, so resolving any other would expose its name and path
  def picker_records(owner, relation)
    records = relation.with_route.to_a
    return records unless owner.is_a?(User)

    rule = Authz::GranularScopes::UserApplicationBoundaryRule.new(owner)
    records.select { |record| rule.allowed_resource?(record) }
  end

  def picker_namespaces(records, typename)
    records.map do |record|
      { id: record.to_global_id.to_s, __typename: typename, name: record.name, fullPath: record.full_path }
    end
  end
end
