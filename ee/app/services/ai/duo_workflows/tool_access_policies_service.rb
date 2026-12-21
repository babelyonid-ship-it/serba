# frozen_string_literal: true

module Ai
  module DuoWorkflows
    # Resolves the tool access policy DWS enforces for a session, for both the token claim
    # and the workflow's toolAccessPolicy GraphQL field.
    class ToolAccessPoliciesService
      include ::Gitlab::Loggable

      # The first value of the signed `approval_mode` field: https://gitlab.com/gitlab-org/gitlab/-/work_items/613544
      DONT_ASK_APPROVAL_MODE = 'dont_ask'

      def initialize(
        workflow:, root_namespace:, project:, environment:, mcp_config_service:, request_namespace: nil, user: nil
      )
        @workflow = workflow
        @user = user
        @root_namespace = root_namespace
        @project = project
        @environment = environment
        @mcp_config_service = mcp_config_service
        @request_namespace = request_namespace
      end

      # root_namespace and project are caller-supplied, so a policy resolved from them is
      # not necessarily the one the executed workflow is subject to.
      # @raise [::Ai::ToolRules::ResolutionService::UnresolvedError] when resolution fails for a governed session
      def execute
        container = workflow&.resource_parent

        # Without a container everything below falls back to the request context, which
        # is what this no longer trusts.
        return no_tool_access_policies if workflow && container.nil?

        governance_namespace = container&.root_ancestor || root_namespace
        governance_surface = governance_surface_for(governance_namespace)

        own_project =
          if container.is_a?(::Project)
            container
          elsif workflow.nil?
            project
          end

        # The lists must stay empty: DWS reads empty allow/ask/deny as governance inactive and
        # keeps the client's pre-approvals. A non-empty allow would replace them.
        # Pinned DWS-side by test_compile_and_run_graph_keeps_client_preapproved_when_governance_inactive.
        if ::Ai::ToolRules::GovernanceSurface.ungoverned?(governance_surface)
          return ungoverned_tool_access_policies(governance_namespace, own_project)
        end

        governance_surface ||= :web

        policy = resolve_rules(governance_namespace, governance_surface, own_project)
        raise ::Ai::ToolRules::ResolutionService::UnresolvedError, 'Tool rules could not be resolved' unless policy

        policy = tighten_with_requested_project(policy, governance_namespace, governance_surface, own_project)

        # MCP pre-approvals are appended after governance has resolved, so a verdict
        # has to be subtracted again here or the append outlives it.
        allowed_tools = policy[:pre_approved_tools] + mcp_config_service.preapproved_tool_names
        allowed_tools -= policy[:ask_tools]
        allowed_tools -= policy[:denied_tools]
        denied_tools = policy[:denied_tools]

        if cant_ask_local_session?(governance_surface)
          allowed_tools, denied_tools = apply_cant_ask_bridge(
            policy, governance_namespace, own_project, container, governance_surface, [allowed_tools, denied_tools]
          )
        end

        policies = with_first_party_tools(
          { allow: allowed_tools.uniq, ask: policy[:ask_tools], deny: denied_tools },
          governance_namespace,
          policy[:first_party_tools]
        )
        # Part of the policy itself, so a client cannot drop it the way it could a flag header.
        # Without a workflow, a subgroup rollout follows the project or namespace the request names.
        policies[:ceiling] = true if governance_ceiling?(container, own_project, governance_namespace)
        apply_dont_ask_approval_mode(policies, governance_surface)
        with_promote(
          policies, policy, governance_surface, requested_project_to_tighten(governance_namespace, own_project)
        )
      end

      private

      attr_reader :workflow, :root_namespace, :project, :environment, :mcp_config_service, :request_namespace

      # The workflow's own user governs a session it names, never the requester.
      def acting_user
        workflow ? workflow.user : @user
      end

      # The ceiling only tightens, so following a caller-named namespace cannot loosen a session.
      def governance_ceiling?(container, own_project, governance_namespace)
        ::Ai::DuoWorkflows::GovernanceCeiling.enabled?(
          container || own_project || request_namespace || governance_namespace
        )
      end

      # Returns the raw surface. Defaulting to :web here would swallow UNGOVERNED, and an
      # ungoverned session must not be resolved at all.
      def governance_surface_for(governance_namespace)
        # A named session never lets the request pick its surface.
        return ::Ai::ToolRules::GovernanceSurface.from_workflow(workflow) if workflow

        ::Ai::ToolRules::GovernanceSurface.for(environment: environment, container: governance_namespace)
      end

      def resolve_rules(namespace, surface, project, user: acting_user)
        ::Ai::ToolRules::ResolutionService.session_payload(
          namespace: namespace, surface: surface, project: project, user: user
        )&.slice(:pre_approved_tools, :ask_tools, :denied_tools, :first_party_tools, :default_ask_tools)
      end

      # A project the workflow does not run in may only restrict this policy, never widen it.
      def tighten_with_requested_project(policy, namespace, surface, own_project)
        requested = requested_project_to_tighten(namespace, own_project)
        return policy unless requested

        # No user: policy already carries the paying group's rules, which take no project, and
        # strictest keeps them either way.
        # Falling back is safe: the workflow's own policy is already authoritative for it.
        tightened = resolve_rules(namespace, surface, requested, user: nil)
        return policy unless tightened

        # Pre-approvals are intersected, not subtracted: the project's own resolution is
        # authoritative for what it pre-approves, so a tool it leaves out drops here whether
        # a rule or a group verdict removed it.
        ::Ai::ToolRules::ResolutionService.strictest(policy, tightened)
      end

      def requested_project_to_tighten(namespace, own_project)
        requested = project
        return if requested.nil? || requested == own_project
        return unless requested.root_ancestor.id == namespace.id

        requested
      end

      # @note No workflow (the pre-connect `/ws` handshake) makes no claim, so it never applies the bridge.
      def cant_ask_user?
        return false unless workflow

        workflow.allow_agent_to_request_user == false
      end

      # @note Only client-executed sessions: an unclassified row on a local environment keeps halting.
      def cant_ask_local_session?(surface)
        cant_ask_user? && workflow.executed_by_client? && ::Ai::ToolRules::GovernanceSurface.local?(surface)
      end

      # @note Uses the same consent `AutoModePromotion.promote_list` checks, but only moves tools
      #   to `allow` when the surface is one `AutoModePromotion::SURFACES` also promotes; every
      #   other local surface always denies them instead.
      # @todo Remove once explicit approval modes exist: https://gitlab.com/gitlab-org/gitlab/-/work_items/613544
      def apply_cant_ask_bridge(policy, namespace, own_project, container, surface, tool_lists)
        allowed_tools, denied_tools = tool_lists
        default_ask_tools = policy[:default_ask_tools] - allowed_tools - denied_tools - policy[:ask_tools]
        return tool_lists if default_ask_tools.empty?

        consented = promotable_surface?(surface) && cant_ask_consented?(container, namespace, own_project)
        log_cant_ask_bridge_applied(namespace, container, surface, consented, default_ask_tools)

        return [allowed_tools + default_ask_tools, denied_tools] if consented

        [allowed_tools, denied_tools + default_ask_tools]
      end

      # @note Lets DWS deny, not halt on, a tool Rails could not rule on, since nobody can approve it.
      # @see https://gitlab.com/gitlab-org/modelops/applied-ml/code-suggestions/ai-assist/-/work_items/4387
      def apply_dont_ask_approval_mode(policies, surface)
        policies[:approval_mode] = DONT_ASK_APPROVAL_MODE if cant_ask_local_session?(surface)
      end

      def promotable_surface?(surface)
        ::Ai::ToolRules::AutoModePromotion::SURFACES.include?(surface.to_sym)
      end

      def cant_ask_consented?(consent_container, namespace, own_project)
        return false unless ::Ai::DuoSettings::AutoMode.consented?(container: consent_container)

        requested = requested_project_to_tighten(namespace, own_project)
        !requested || ::Ai::DuoSettings::AutoMode.consented?(container: requested)
      end

      def log_cant_ask_bridge_applied(namespace, consent_container, surface, consented, moved_tools)
        Gitlab::AppLogger.info(
          build_structured_payload_labkit(
            message: 'Applied the cant-ask-user tool access bridge',
            ::Labkit::Fields::DUO_WORKFLOW_ID => workflow.id,
            ::Labkit::Fields::GL_ROOT_NAMESPACE_ID => namespace.id,
            ::Labkit::Fields::GL_ORGANIZATION_ID => workflow.organization_id,
            ::Labkit::Fields::GL_PROJECT_ID => consent_container.is_a?(::Project) ? consent_container.id : nil,
            surface: surface,
            consented: consented,
            moved_tool_count: moved_tools.size,
            moved_tools: moved_tools,
            moved_to: consented ? 'allow' : 'deny'
          )
        )
      end

      # Fail-closed: without first_party_tools DWS exempts no client tool, so it prompts.
      def no_tool_access_policies
        { allow: [], ask: [], deny: [] }
      end

      # Only the first-party map carries a verdict here, resolved from the stored rules like
      # the governed path: DWS still recognises first-party tools and honours an admin rule.
      def ungoverned_tool_access_policies(namespace, own_project)
        return no_tool_access_policies if ::Ai::ToolRules::FirstPartyTools.for(namespace).empty?

        verdicts = local_first_party_verdicts(namespace, own_project)
        requested = requested_project_to_tighten(namespace, own_project)
        if requested
          verdicts = ::Ai::ToolRules::ResolutionService.most_restrictive_verdicts(
            verdicts, local_first_party_verdicts(namespace, requested)
          )
        end

        no_tool_access_policies.merge(first_party_tools: verdicts)
      end

      def local_first_party_verdicts(namespace, project)
        ::Ai::ToolRules::ResolutionService.session_payload(
          namespace: namespace, surface: ::Ai::ToolRules::GovernanceSurface::UNGOVERNED, project: project
        )[:first_party_tools]
      end

      # @note The cant-ask bridge above already decided these tools' fate; this never adds a
      #   `promote` key for a session it applied to.
      def with_promote(policies, policy, surface, requested_project)
        return policies if cant_ask_local_session?(surface)

        promote = ::Ai::ToolRules::AutoModePromotion.promote_list(
          policy: policy, surface: surface, container: workflow&.resource_parent, requested_project: requested_project
        )
        return policies if promote.nil?

        policies.merge(promote: promote - mcp_config_service.preapproved_tool_names)
      end

      # Flag off for the root group sends no key at all, which DWS already handles for an
      # older Rails.
      def with_first_party_tools(policies, governance_namespace, verdicts)
        return policies if ::Ai::ToolRules::FirstPartyTools.for(governance_namespace).empty?

        policies.merge(first_party_tools: verdicts)
      end
    end
  end
end
