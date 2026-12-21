# frozen_string_literal: true

module Security
  module ScanProfiles
    # Starts the whole-repository Business Logic scan on a project's default branch,
    # for a project that has a Business Logic scan profile applied.
    class RunService
      include ::Gitlab::Utils::Executable

      GOAL = 'Scan the whole repository for business logic vulnerabilities'
      LEASE_TTL = 2.minutes

      FEATURE_DISABLED_ERROR = 'Running a scan from a scan profile is not available for this project.'
      NOT_ENABLED_ERROR = 'Business Logic scanning is not enabled for this project. ' \
        'Enable the Business Logic Security flow in the group settings.'
      NO_PROFILE_ERROR = 'No Business Logic scan profile is applied to this project. ' \
        'Apply one to the project, then run the scan again.'
      NO_DEFAULT_BRANCH_ERROR = 'The project has no default branch to scan. ' \
        'Push a commit to create one, then run the scan again.'
      ALREADY_RUNNING_ERROR = 'A Business Logic scan is already starting for this project. ' \
        'Wait a couple of minutes before running it again.'

      # Why a start was refused, in words that say what to change. Other refusals keep their own message.
      START_FAILURE_ERRORS = {
        usage_quota_exceeded: 'The top-level group has no GitLab Credits left. ' \
          'Add credits or wait for the next billing period, then run the scan again.',
        usage_billing_forbidden: 'GitLab Credits billing is not available for the top-level group. ' \
          'Ask a group owner to check the subscription, then run the scan again.',
        concurrent_scan_limit: 'The top-level group already has the maximum number of Business Logic scans ' \
          'running. Wait for one of them to finish, then run the scan again.',
        flow_not_enabled: NOT_ENABLED_ERROR,
        cannot_create_workflow_pipeline: 'You cannot start a scan for this project. Starting one needs the ' \
          'Developer role or higher and GitLab Duo Agent Platform turned on for the project. Ask a Developer ' \
          'or higher to run the scan, or ask a group owner to check the Duo settings.'
      }.freeze

      AUDIT_EVENT_NAME = 'security_scan_profile_run'
      DEFAULT_MODEL = 'gitlab_default'

      def initialize(project:, current_user:, estimate: nil)
        @project = project
        @current_user = current_user
        @estimate = estimate
      end

      def execute
        error = precondition_error
        return error if error

        lease_key = "security_scan_profile_run:#{project.id}"
        lease_uuid = ::Gitlab::ExclusiveLease.new(lease_key, timeout: LEASE_TTL.to_i).try_obtain
        return error_response(ALREADY_RUNNING_ERROR, :already_running) unless lease_uuid

        result = ::Ai::DuoWorkflows::CreateAndStartWorkflowService.new(
          container: project,
          current_user: current_user,
          goal: GOAL,
          source_branch: project.default_branch,
          workflow_definition: flow
        ).execute

        # Only a started scan keeps the lease, which debounces repeated requests; a failed start releases it.
        if result.error?
          ::Gitlab::ExclusiveLease.cancel(lease_key, lease_uuid)
          message = START_FAILURE_ERRORS[result.reason]
          return message ? error_response(message, result.reason) : result
        end

        audit_run(result.payload[:workflow])
        result
      rescue StandardError
        ::Gitlab::ExclusiveLease.cancel(lease_key, lease_uuid) if lease_uuid
        raise
      end

      private

      attr_reader :project, :current_user, :estimate

      def flow
        ::Ai::Catalog::FoundationalFlow.bl_security_experimental
      end

      def precondition_error
        unless ::Feature.enabled?(:security_scan_profile_run, project.root_ancestor)
          return error_response(FEATURE_DISABLED_ERROR, :feature_disabled)
        end

        unless ::Ai::Catalog::FoundationalFlow::BlSecurity::Definition.scan_profiles_enabled_for?(project.root_ancestor)
          return error_response(NOT_ENABLED_ERROR, :flow_not_enabled)
        end

        return error_response(NO_DEFAULT_BRANCH_ERROR, :no_default_branch) if project.default_branch.blank?
        return if project.security_scan_profile_for(:business_logic)

        error_response(NO_PROFILE_ERROR, :no_profile)
      end

      def audit_run(workflow)
        ::Gitlab::Audit::Auditor.audit(
          name: AUDIT_EVENT_NAME,
          author: current_user,
          scope: audit_scope,
          target: workflow,
          target_details: "#{workflow.workflow_definition} session #{workflow.id}",
          message: "Started a Business Logic security scan of #{project.full_path} from the scan profile",
          additional_details: audit_details(workflow)
        )
      rescue StandardError => e
        ::Gitlab::ErrorTracking.track_exception(e, project_id: project.id, workflow_id: workflow&.id)
      end

      def audit_scope
        # A group's audit log lists events recorded on the group, not on its projects, and credits bill to
        # the top-level group; a project in a personal namespace has no group.
        project.group ? project.root_ancestor : project
      end

      def audit_details(workflow)
        recorded_estimate = estimate || scan_estimate

        {
          workflow_id: workflow.id,
          model: recorded_estimate&.dig(:model).presence || model,
          estimate: recorded_estimate,
          scan_effort: scan_effort
        }.compact
      end

      def model
        setting = ::Ai::ModelSelection::NamespaceFeatureSetting.find_or_initialize_by_feature(
          project.root_ancestor, :bl_security
        )

        setting&.offered_model_ref.presence || DEFAULT_MODEL
      end

      def scan_estimate
        result = ScanEstimateService.new(project: project, user: current_user).execute

        { state: result.state.to_s, min: result.min, max: result.max, model: result.model,
          effort: result.effort }.compact
      rescue StandardError => e
        ::Gitlab::ErrorTracking.track_exception(e, project_id: project.id)
        nil
      end

      def scan_effort
        return unless flow.enabled_for?(project.root_ancestor)

        ::Ai::Catalog::FoundationalFlow::BlSecurity::Context.scan_effort_for(project)
      end

      def error_response(message, reason)
        ServiceResponse.error(message: message, reason: reason)
      end
    end
  end
end
