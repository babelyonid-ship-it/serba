# frozen_string_literal: true

module Types
  module SecurityOrchestration # rubocop:disable Gitlab/BoundedContexts -- Existing module
    class SecurityPolicyLimitsType < BaseObject
      graphql_name 'SecurityPolicyLimits'

      include ::Gitlab::Utils::StrongMemoize

      description 'Limits that apply to security policies of a group or project.'

      authorize :read_security_orchestration_policies

      authorize_granular_token parent_authorizes: :read_security_policy

      field :scan_execution, ::Types::SecurityOrchestration::ScanExecutionPolicyLimitsType,
        null: false,
        calls_gitaly: true,
        description: 'Limits for scan execution policies.'

      field :approval, ::Types::SecurityOrchestration::SecurityPolicyTypeLimitsType,
        null: false,
        calls_gitaly: true,
        description: 'Limits for merge request approval policies.'

      field :pipeline_execution, ::Types::SecurityOrchestration::SecurityPolicyTypeLimitsType,
        null: false,
        calls_gitaly: true,
        description: 'Limits for pipeline execution policies.'

      field :vulnerability_management, ::Types::SecurityOrchestration::SecurityPolicyTypeLimitsType,
        null: false,
        calls_gitaly: true,
        description: 'Limits for vulnerability management policies.'

      def scan_execution
        limit = limit_service.scan_execution_policies_per_configuration_limit

        type_limits(limit, &:active_scan_execution_policies).merge(
          max_actions: ::Gitlab::CurrentSettings.scan_execution_policies_action_limit,
          max_schedules: ::Gitlab::CurrentSettings.scan_execution_policies_schedule_limit
        )
      end

      def approval
        type_limits(limit_service.approval_policies_per_configuration_limit, &:active_scan_result_policies)
      end

      def pipeline_execution
        type_limits(
          limit_service.pipeline_execution_policies_per_configuration_limit,
          &:active_pipeline_execution_policies
        )
      end

      def vulnerability_management
        type_limits(
          limit_service.vulnerability_management_policies_per_configuration_limit,
          &:active_vulnerability_management_policies
        )
      end

      private

      def type_limits(limit)
        active_count = (configuration && yield(configuration).length) || 0

        { max_allowed: limit, max_active_reached: active_count >= limit }
      end

      def configuration
        object.security_orchestration_policy_configuration
      end
      strong_memoize_attr :configuration

      def limit_service
        ::Security::SecurityOrchestrationPolicies::LimitService.new(container: object)
      end
      strong_memoize_attr :limit_service
    end
  end
end
