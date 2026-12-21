# frozen_string_literal: true

module ComplianceManagement
  module ComplianceRequirements
    module Fields
      class AgentBranchRestrictionsEnforced
        include Gitlab::Utils::StrongMemoize

        DUO_AGENT_BRANCH_PREFIX = 'duo/'
        DUO_DEVELOPER_BACKUP_BRANCH_PREFIX = 'duo-developer-backup/'

        def initialize(project)
          @project = project
        end

        def value
          group = project.group
          return :not_applicable unless group
          return :not_applicable unless ::Ai::DuoWorkflow.duo_agent_platform_available?(group)
          return :not_applicable if agents.empty?

          default_branch_closed_to_agents? && agents_kept_to_duo_branches?
        end

        private

        attr_reader :project

        # @note Composite accounts cover catalog flows and the instance account. Trigger accounts are
        #   read from the triggers: autonomous ones cannot be composite, and a config file trigger
        #   can name a service account without composite identity.
        # @note Consumer accounts without composite identity are not counted: the Agent Platform only
        #   issues them a token through CreateCompositeOauthAccessTokenService, which refuses them.
        def agents
          flow_triggers = ::Ai::FlowTrigger.for_projects(project.id).active
          authorized = project.authorized_users

          CompositeIdentityServiceAccountsFinder.new(project).execute
            .or(authorized.id_in(flow_triggers.select(:autonomous_service_account_id)))
            .or(authorized.id_in(flow_triggers.select(:user_id)))
            .active
            .to_a
            .tap { |accounts| project.team.max_member_access_for_user_ids(accounts.map(&:id)) }
        end
        strong_memoize_attr :agents

        def protected_branches
          project.all_protected_branches.preload_access_levels.to_a
        end
        strong_memoize_attr :protected_branches

        def default_branch_closed_to_agents?
          rules = ::ProtectedBranch.matching(project.default_branch_or_main, protected_refs: protected_branches)
          return empty_repo_default_branch_closed_to_agents?(rules) if project.empty_repo?

          rules.any? && rules.none? { |rule| agent_can_push?(rule) }
        end

        # @note Mirrors {ProtectedBranch.protected_ref_accessible_to?}: before the first push, the
        #   group's default branch protection decides who can create the default branch. The exception
        #   for security policy management projects is not mirrored.
        def empty_repo_default_branch_closed_to_agents?(rules)
          return false unless project.default_branch_protected? || rules.any?

          agents.none? { |agent| agent_can_push_initial_commit?(agent) } &&
            rules.none? { |rule| agent_can_push?(rule) }
        end

        def agent_can_push_initial_commit?(agent)
          default_branch_protection.can_initial_push?(project.team.max_member_access(agent.id)) ||
            ::Ability.allowed?(agent, :push_code_to_protected_branches, project, composite_identity_check: false)
        end

        def default_branch_protection
          ::Gitlab::Access::DefaultBranchProtection.new(project.namespace.default_branch_protection_settings)
        end
        strong_memoize_attr :default_branch_protection

        # @note No setting confines an account to a branch pattern, so a duo/ rule must exist
        #   and no protected rule outside the agent prefixes may let an agent push.
        def agents_kept_to_duo_branches?
          agent_rules, other_rules = protected_branches.partition do |rule|
            rule.name.start_with?(DUO_AGENT_BRANCH_PREFIX, DUO_DEVELOPER_BACKUP_BRANCH_PREFIX)
          end

          agent_rules.any? { |rule| rule.name.start_with?(DUO_AGENT_BRANCH_PREFIX) } &&
            other_rules.none? { |rule| agent_can_push?(rule) }
        end

        # @todo Count agents that an approval policy lets bypass protected branch rules on push: https://gitlab.com/gitlab-org/gitlab/-/work_items/647522
        def agent_can_push?(protected_branch)
          protected_branch.push_access_levels.any? do |access_level|
            agents.any? { |agent| agent_push_allowed?(access_level, agent) }
          end
        end

        # @note Mirrors {ProtectedRefAccess#check_access}. Group and custom role levels are batched across
        #   agents, and role levels skip the composite identity half of `can?`, which always fails
        #   without a linked human.
        def agent_push_allowed?(access_level, agent)
          case access_level.type
          when :role then role_push_allowed?(access_level, agent)
          when :group then group_push_agent_ids(access_level).include?(agent.id)
          when :member_role then member_role_push_allowed?(access_level, agent)
          else access_level.check_access(agent, project)
          end
        end

        def role_push_allowed?(access_level, agent)
          return false if access_level.access_level == ::Gitlab::Access::NO_ACCESS

          if access_level.access_level == ::Gitlab::Access::ADMIN
            return agent.admin? # rubocop:disable Cop/UserAdmin -- same check as ProtectedRefAccess#check_access
          end

          ::Ability.allowed?(agent, :push_code, project, composite_identity_check: false) &&
            project.team.max_member_access(agent.id) >= access_level.access_level
        end

        # @note Same checks as {EE::ProtectedRefAccess#group_access_allowed?}, but the group link is
        #   checked once per level and the group membership of all agents is read at once.
        def group_push_agent_ids(access_level)
          strong_memoize_with(:group_push_agent_ids, access_level.id) do
            # rubocop:disable CodeReuse/ActiveRecord -- batched form of EE::ProtectedRefAccess#group_access_allowed?
            linked = project.project_group_links.in_group(access_level.group_id)
              .where(group_access: ::EE::ProtectedRefAccess::DEVELOPER_OWNER_ACCESS).exists?
            next Set.new unless linked

            access_level.group.members.with_user(agents)
              .where(access_level: ::EE::ProtectedRefAccess::DEVELOPER_OWNER_ACCESS)
              .to_set(&:user_id)
            # rubocop:enable CodeReuse/ActiveRecord
          end
        end

        def member_role_push_allowed?(access_level, agent)
          access_level.custom_roles_licensed?(project) && agent_member_role_ids[agent.id] == access_level.member_role_id
        end

        # @note Batched form of {EE::ProtectedBranchAccess#find_member_for_user_for_project}: a project
        #   membership wins over a membership in the project's group hierarchy.
        def agent_member_role_ids
          project_members = project.members.with_user(agents).index_by(&:user_id)
          outside_agents = agents.reject { |agent| project_members.key?(agent.id) }
          group_members =
            if outside_agents.any? && project.group
              project.group.members_with_parents.with_user(outside_agents).group_by(&:user_id).transform_values(&:first)
            else
              {}
            end

          project_members.merge(group_members).transform_values(&:member_role_id)
        end
        strong_memoize_attr :agent_member_role_ids
      end
    end
  end
end
