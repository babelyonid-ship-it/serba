# frozen_string_literal: true

module SecretsManagement
  module CiVariablesMigration
    # The GitLab Duo sessions started for a migration run, kept in shared state so the migration page can poll them.
    # Each session is its own hash field, so a job adding one and a retry replacing another don't overwrite each other.
    class DuoSessions
      EXPIRES_IN = 1.hour

      def initialize(run)
        @run = run
      end

      # @note Each session holds `session_id`, `workflow_id` and `branch`, or `error` and `error_reason` when it
      #   didn't start, and the `migrated` secrets and `failed_keys` it was given.
      def all
        sessions = Gitlab::Redis::SharedState.with { |redis| redis.hvals(redis_key) }
        sessions.map { |json| Gitlab::Json::SafeParser.parse(json).deep_symbolize_keys }
          .sort_by { |session| session[:added_at] }
      end

      def find(id)
        all.find { |session| session[:session_id] == id }
      end

      def add(result, migrated:, failed_keys:)
        write(build(SecureRandom.uuid, result, migrated, failed_keys).merge(added_at: Time.current.to_f))
      end

      # @note Replaces the session, so the one that starts again keeps its place in the list.
      def replace(session, result)
        write(build(session[:session_id], result, session[:migrated], session[:failed_keys])
          .merge(added_at: session[:added_at].to_f))
      end

      # @note Adds the `status` of each session's workflow and the `merge_request` it opened, with one query each.
      def with_progress
        progress(all)
      end

      def progress_for(session)
        progress([session]).first
      end

      def retryable?(session)
        return true if session[:error].present?

        workflow = workflows.id_in(session[:workflow_id])
        return true if workflow.with_status(:failed, :stopped).exists?

        # A continuable session rests in idle after its turn instead of finishing.
        workflow.with_status(:finished, :idle).exists? && !merge_requests_from(session[:branch]).exists?
      end

      private

      attr_reader :run

      def project
        run.namespace.project
      end

      def progress(sessions)
        workflow_ids = sessions.filter_map { |session| session[:workflow_id] }
        return sessions if workflow_ids.empty?

        branches = sessions.filter_map { |session| session[:branch] }
        workflows_by_id = workflows.id_in(workflow_ids).index_by(&:id)
        merge_requests_by_branch = merge_requests_from(branches).group_by(&:source_branch)

        sessions.map do |session|
          merge_request = merge_requests_by_branch[session[:branch]]&.min_by(&:id)

          session.merge(status: workflows_by_id[session[:workflow_id]]&.status, merge_request: merge_request)
        end
      end

      # @note Only the project's own branch, so a fork's merge request from a branch of the same name doesn't match.
      def merge_requests_from(branches)
        project.merge_requests.from_project(project).by_source_branch(branches)
      end

      def workflows
        ::Ai::DuoWorkflows::Workflow.for_project(project)
      end

      def build(id, result, migrated, failed_keys)
        session = { session_id: id, migrated: migrated, failed_keys: failed_keys }
        session.merge!(workflow_id: nil, branch: nil, error: nil, error_reason: nil)
        return session.merge(error: result.errors.join(' '), error_reason: result.reason) unless result.success?

        session.merge(workflow_id: result.payload[:workflow].id, branch: result.payload[:branch])
      end

      def write(session)
        Gitlab::Redis::SharedState.with do |redis|
          redis.multi do |multi|
            multi.hset(redis_key, session[:session_id], Gitlab::Json.dump(session))
            multi.expire(redis_key, EXPIRES_IN.to_i)
          end
        end
      end

      def redis_key
        "secrets_management:ci_variables_migration_duo_sessions:#{run.id}"
      end
    end
  end
end
