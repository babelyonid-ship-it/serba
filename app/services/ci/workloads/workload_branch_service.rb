# frozen_string_literal: true

module Ci
  module Workloads
    class WorkloadBranchService
      include Gitlab::Loggable

      def initialize(project:, source_branch:, current_user:)
        @project = project
        @current_user = current_user
        @source_branch = source_branch
      end

      def execute
        return repository_empty_response if @project.empty_repo?

        workload_ref = "workloads/#{SecureRandom.hex[0..10]}"
        requested_ref = @source_branch.presence
        branch_found = requested_ref && @project.repository.branch_exists?(requested_ref)
        source_ref = branch_found ? requested_ref : default_branch
        fell_back = requested_ref.present? && !branch_found
        log_default_branch_fallback(workload_ref) if fell_back

        response = create_internal_refs(source_ref, workload_ref)
        return response if response.error?

        ServiceResponse.success(payload: response.payload.merge(
          source_branch: source_ref,
          requested_source_branch: requested_ref,
          fell_back_to_default_branch: fell_back
        ))
      rescue Gitlab::Git::CommandError => e
        Gitlab::ErrorTracking.track_exception(e)
        ServiceResponse.error(message: 'Failed to create workload ref', reason: :git_command_error)
      end

      private

      def repository_empty_response
        ServiceResponse.error(message: 'Repository is empty', reason: :repository_empty)
      end

      def create_internal_refs(source_ref, workload_ref)
        source_sha = @project.repository.commit(source_ref)&.sha
        return ServiceResponse.error(message: 'Source ref not found', reason: :source_ref_not_found) unless source_sha

        workload_ref_path = "refs/#{workload_ref}"
        if @project.repository.ref_exists?(workload_ref_path)
          return ServiceResponse.error(message: 'Ref already exists', reason: :ref_already_exists)
        end

        result = @project.repository.create_ref(source_sha, workload_ref_path)
        return ServiceResponse.error(message: 'Error in git ref creation', reason: :ref_creation_failed) unless result

        ServiceResponse.success(payload: { ref: workload_ref_path, sha: source_sha })
      end

      def log_default_branch_fallback(workload_ref)
        Gitlab::AppLogger.warn(
          build_structured_payload_labkit(
            message: 'Requested source branch does not exist, falling back to the default branch',
            Labkit::Fields::GL_PROJECT_ID => @project.id,
            workload_ref: "refs/#{workload_ref}"
          )
        )
      end

      def default_branch
        @project.default_branch_or_main
      end
    end
  end
end
