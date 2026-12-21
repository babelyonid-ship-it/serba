# frozen_string_literal: true

module Security
  module DependencyFirewall
    module JobInjection
      # Abstract: builds one Dependency Firewall feature's job scripts for a project. Holds the gates every
      # feature shares (firewall reachable, a policy applies); each subclass adds only its own flags.
      class Builder
        def initialize(project)
          raise Gitlab::AbstractMethodError if instance_of?(Builder)

          @project = project
        end

        # @note Returns the keyword arguments for the feature's Processor, or nil to skip the feature.
        def scripts
          return unless enabled?
          return unless ::Security::DependencyFirewall::Availability.accessible_for?(project)
          return unless applicable_policy?

          build_scripts
        end

        private

        attr_reader :project

        # @note The feature's own flags. Checked first: cheap, and skips the policy lookup.
        def enabled?
          raise Gitlab::AbstractMethodError
        end

        def build_scripts
          raise Gitlab::AbstractMethodError
        end

        def enforced?
          ::Security::DependencyFirewall::Availability.enforced_for?(project)
        end

        def applicable_policy?
          scope_checker = ::Security::SecurityOrchestrationPolicies::PolicyScopeChecker.new(project: project)

          ::Gitlab::Security::Orchestration::ProjectPolicyConfigurations.new(project).all.any? do |config|
            (config.active_dependency_firewall_policies || []).any? do |policy|
              scope_checker.policy_applicable?(policy, configuration: config)
            end
          end
        end
      end
    end
  end
end
