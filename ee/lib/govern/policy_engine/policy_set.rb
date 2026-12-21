# frozen_string_literal: true

module Govern
  module PolicyEngine
    # The active policies GLAZ evaluates for one project and trigger, in the
    # shape Gitlab::Glaz::GovernPolicyEngine#evaluate takes as policies:.
    #
    # Read through the Policy Store interface, never Govern::Policy, so the
    # store can move to a separate service. Handing them over avoids a fetch by
    # the engine over the REST API, which was Rails calling itself.
    #
    # Read from policy-platform instead where it is the one serving.
    #
    # Group-authored policies reach a project only through its ancestor
    # chain; a policy stamped with any other namespace is left out, so it
    # never enforces outside its subtree. Organization-wide policies always
    # apply.
    class PolicySet
      TooManyPolicies = Class.new(StandardError)

      # A policy whose rules do not merge into a program. Kept apart from
      # Gitlab::PolicyStore::Error, which a store fault can raise as well.
      InvalidPolicy = Class.new(StandardError)

      EVALUATION_LIMIT = ::Gitlab::PolicyStore::Ports::PolicyRepository::MAX_PER_PAGE

      def self.for(project:, trigger:)
        new(project: project, trigger: trigger).to_a
      end

      def self.any?(project:, trigger:)
        new(project: project, trigger: trigger).any?
      end

      # @note In the store, a nil id matches the organization-wide policies.
      # @note On policy-platform, a personal project sends its user namespace, which owns no
      #   policy, so the listing holds only the organization's own: an empty list would
      #   mean every policy.
      def self.namespace_ids(project)
        return project.namespace.traversal_ids if ::Govern::PolicyPlatform.serving?

        [nil, *project.group&.traversal_ids]
      end

      # @note nil for an organization-wide policy.
      def self.owner_id(policy)
        policy.is_a?(::Govern::PolicyPlatform::Policy) ? policy.owner_namespace_id : policy.namespace_id
      end

      def self.applies?(policy, namespace_ids)
        owner = owner_id(policy)

        owner.nil? || namespace_ids.include?(owner)
      end

      # @note GLAZ takes integer policy ids, so each payload gets its position as id and
      #   carries the platform id as policy_id.
      def self.payloads(policies, organization_id:)
        policies.each.with_index(1).map do |policy, engine_id|
          raise InvalidPolicy, "policy #{policy.id} has no compiled program" if policy.policy_rego.blank?

          {
            id: engine_id,
            policy_id: policy.id,
            name: policy.display_name,
            version: policy.version,
            trigger_type: policy.trigger_key,
            organization_id: organization_id,
            namespace_id: policy.owner_namespace_id,
            mode: policy.mode,
            scope_rego: policy.scope_rego,
            scope_dimensions: policy.scope_dimensions,
            policy_rego: policy.policy_rego,
            rules: policy.rules,
            actions: policy.actions,
            # policy-platform sends no details, rather than nil, for a policy it derived none for.
            violation_details: policy.violation_details.presence
          }
        end
      end

      # @note A merge failure is raised as InvalidPolicy: the policy has no evaluable
      #   content, which the caller must not read as allow.
      def self.payload(policy)
        {
          id: policy.id,
          name: policy.name,
          version: policy.version,
          trigger_type: policy.trigger_type,
          organization_id: policy.organization_id,
          namespace_id: policy.namespace_id,
          mode: policy.mode,
          scope_rego: policy.scope_rego,
          scope_dimensions: policy.scope_dimensions,
          policy_rego: Gitlab::PolicyStore::RuleProgramMerger.new(policy.rules).merge,
          rules: policy.rules,
          actions: policy.actions,
          violation_details: policy.violation_details
        }
      rescue Gitlab::PolicyStore::Error => e
        raise InvalidPolicy, "policy #{policy.id}: #{e.message}"
      end

      def initialize(project:, trigger:)
        @project = project
        @trigger = trigger
      end

      # @note policy-platform refuses a list filter on a trigger it does not know, so no policy can hold one.
      def to_a
        return [] unless TriggerVocabulary.known?(trigger)

        ::Govern::PolicyPlatform.serving? ? platform_payloads : store_payloads
      end

      # @note An unknown trigger holds no policy, as in #to_a.
      # @note On policy-platform this asks for one policy and does not drop one owned outside the
      #   project's ancestors. The evaluation that follows a true answer drops it.
      def any?
        return false unless TriggerVocabulary.known?(trigger)
        return !store_list(per_page: 1).empty? unless ::Govern::PolicyPlatform.serving?

        ::Govern::PolicyPlatform::Pager.any_owned_policy?(
          ::Govern::PolicyPlatform.client(project.organization), **platform_filter(self.class.namespace_ids(project))
        )
      end

      private

      attr_reader :project, :trigger

      # @note policy-platform lists no policy owned by another namespace, and a listed
      #   one is dropped anyway, so a policy never enforces outside its subtree.
      def platform_payloads
        policies = platform_policies

        raise_too_many_policies if policies.size > EVALUATION_LIMIT

        self.class.payloads(policies, organization_id: project.organization_id)
      end

      def platform_policies
        namespace_ids = self.class.namespace_ids(project)

        ::Govern::PolicyPlatform::Pager.list_policies(
          ::Govern::PolicyPlatform.client(project.organization), **platform_filter(namespace_ids)
        ).select { |policy| self.class.applies?(policy, namespace_ids) }
      end

      def platform_filter(namespace_ids)
        {
          owner_namespace_ids: namespace_ids,
          trigger_keys: [trigger],
          lifecycle_states: [::Govern::PolicyPlatform::Vocabulary::LIFECYCLE_STATE_ACTIVE]
        }
      end

      def store_payloads
        page = store_list(per_page: EVALUATION_LIMIT)

        raise_too_many_policies if page.has_next_page?

        page.map { |policy| self.class.payload(policy) }
      end

      def store_list(per_page:)
        ::Gitlab::PolicyStore.list(
          organization_id: project.organization_id,
          trigger_type: trigger,
          namespace_ids: self.class.namespace_ids(project),
          lifecycle_state: ::Gitlab::PolicyStore::Ports::PolicyRepository::DEFAULT_LIFECYCLE_STATE,
          per_page: per_page
        )
      end

      def raise_too_many_policies
        raise TooManyPolicies,
          "more than #{EVALUATION_LIMIT} active #{trigger} policies for organization #{project.organization_id}"
      end
    end
  end
end
