# frozen_string_literal: true

module ComplianceManagement
  module ComplianceRequirements
    module Fields
      class AgentIdentityCompositeEnforced
        def initialize(project)
          @project = project
        end

        def value
          group = project.group
          return :not_applicable unless group
          return :not_applicable unless ::Ai::DuoWorkflow.duo_agent_platform_available?(group)

          return false if scheduled_automation_active?
          return :not_applicable unless composite_identity_agent_authorized?

          true
        end

        private

        attr_reader :project

        # @note Scheduled policy scans also run without a human user, but a security policy governs them
        #   and users cannot turn them off, so they are not counted.
        def scheduled_automation_active?
          return false unless ::Feature.enabled?(:autonomous_service_account_execution, project)
          return false unless ::Feature.enabled?(:ai_flow_schedules, project)
          return false unless project.root_ancestor.duo_beta_flows_enabled?
          return false unless project.duo_scheduled_triggers_enabled && project.duo_remote_flows_enabled

          ::Ai::FlowTrigger.for_projects(project.id).active.triggered_on(:scheduled).exists?
        end

        def composite_identity_agent_authorized?
          CompositeIdentityServiceAccountsFinder.new(project).execute.exists?
        end
      end
    end
  end
end
