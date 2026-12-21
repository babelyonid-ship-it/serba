# frozen_string_literal: true

module Security
  module SecurityOrchestrationPolicies
    module PolicyStore
      # Counts the projects in a saved policy's scope that violate its rules today, from the
      # violation details compiled on save. What the host cannot decide without the engine
      # (other rule kinds, scopes the resolver cannot cover exactly) is reported as unavailable.
      class ImpactService < BaseService
        # One run reads up to Impact::Analysis::MAX_PROJECTS projects.
        RATE_LIMIT_KEY = :govern_policy_impact

        def execute
          return forbidden_error unless authorized?(:read_govern_policy)
          # A project has no subtree of its own to analyse; the read services
          # accept it as a container, this one does not.
          return unsupported_container_error(project_message) if container.is_a?(::Project)
          # The shared default organization holds every tenant, as CreateService refuses too.
          return unsupported_container_error(default_organization_message) if shared_default_organization?
          return experiment_not_active_error unless experiment_active?
          return unsaved_policy_error if params[:policy_id].blank?

          # A group analyses only the policies it owns: the analysis walks the owner's
          # whole subtree, which reaches past the group for an inherited policy.
          policy = find_writable_policy(params[:policy_id])
          return policy_not_found_error unless policy

          reason = unavailable_reason(policy)
          return ServiceResponse.success(payload: { impact: unavailable(reason) }) if reason
          return rate_limited_error if rate_limited?

          ServiceResponse.success(payload: { impact: impact_of(policy) })
        end

        private

        def shared_default_organization?
          namespace_id.nil? && organization_shared_across_tenants?
        end

        def impact_of(policy)
          evaluator = ::Govern::PolicyEngine::Impact::Evaluators.for(policy)
          return unavailable(:violation_details_unavailable) unless evaluator

          ::Govern::PolicyEngine::Impact::Analysis.new(policy: policy, evaluator: evaluator).execute
        end

        def unavailable_reason(policy)
          ::Govern::PolicyEngine::Impact::Evaluators.unsupported_reason(policy.rules) ||
            ::Govern::PolicyEngine::Impact::ScopeSupport.unsupported_reason(
              policy.policy_scope, scope_rego: (policy.scope_rego if hand_written_scope?(policy))
            )
        end

        # @note The store compiles a policy_scope to scope_rego and derives scope_dimensions with
        #   it. Policies saved before scope_dimensions existed lack them, so one without a
        #   policy_scope is hand-written only when its scope_rego is not the unscoped program.
        def hand_written_scope?(policy)
          return false if policy.policy_scope.present? || !policy.scope_dimensions.nil?

          policy.scope_rego != ::Gitlab::PolicyStore::ScopeTranspiler.new(nil, policy_name: policy.name).transpile
        end

        def unavailable(reason)
          ::Govern::PolicyEngine::Impact::Result.unavailable(reason)
        end

        def unsupported_container_error(message)
          ServiceResponse.error(message: message, reason: :unsupported_container)
        end

        def project_message
          s_('GovernPolicies|Impact analysis is not available for a project. ' \
            'Preview the policy from its group or organization.')
        end

        def default_organization_message
          s_('GovernPolicies|Impact analysis is not available for the default organization. ' \
            'Preview the policy from a group.')
        end

        def rate_limited?
          ::Gitlab::ApplicationRateLimiter.throttled?(RATE_LIMIT_KEY, scope: { user: current_user })
        end

        def rate_limited_error
          ServiceResponse.error(
            message: s_('GovernPolicies|Too many impact analyses were requested. Try again later.'),
            reason: :rate_limited
          )
        end

        def unsaved_policy_error
          ServiceResponse.error(
            message: s_('GovernPolicies|Save the policy first to analyze its impact'), reason: :invalid
          )
        end
      end
    end
  end
end
