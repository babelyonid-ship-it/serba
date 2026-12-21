# frozen_string_literal: true

module SecretsManagement
  module CiVariablesMigration
    # Starts a GitLab Duo session of the project's migration run again, for the same secrets.
    class RetryDuoSessionService < ProjectBaseService
      include RunChecks

      # Covers the retry check, the session start, and its write, so two clicks start one session.
      LEASE_TTL = 1.minute

      def initialize(project, current_user, session_id:)
        super(project, current_user)
        @session_id = session_id
      end

      # @note A start that ran and failed returns an error with its session in the payload.
      def execute
        reason = access_failure_reason || write_failure_reason
        return ServiceResponse.error(message: StartService::FAILURE_MESSAGES.fetch(reason), reason: reason) if reason
        return gone_response unless run

        in_lock(session_lease_key, ttl: LEASE_TTL, retries: 0) { start_again }
      rescue FailedToObtainLockError
        ServiceResponse.error(message: 'The session is already starting again. Refresh to see it.')
      end

      private

      attr_reader :session_id

      def run
        Run.for_namespace(project.project_namespace)
      end
      strong_memoize_attr :run

      def sessions
        DuoSessions.new(run)
      end
      strong_memoize_attr :sessions

      def start_again
        session = sessions.find(session_id)
        return gone_response unless session

        unless sessions.retryable?(session)
          return ServiceResponse.error(message: 'Only a session that did not start or failed can start again.')
        end

        result = start(session)
        sessions.replace(session, result)
        payload = { duo_session: sessions.progress_for(sessions.find(session_id)) }

        return ServiceResponse.success(payload: payload) if result.success?

        ServiceResponse.error(message: result.message, reason: result.reason, payload: payload)
      end

      # @note A raise is tracked and shown on the session instead of an internal server error. The session stays
      #   retryable, so a raise after the workflow was created can still lead to a second workflow.
      def start(session)
        UpdateJobsWithDuoService
          .new(project, current_user, migrated: session[:migrated], failed_keys: session[:failed_keys]).execute
      rescue StandardError => e
        Gitlab::ErrorTracking.track_exception(e, project_id: project.id, run_id: run.id)
        ServiceResponse.error(message: s_('SecretsManagerMigration|GitLab Duo could not start'))
      end

      def gone_response
        ServiceResponse.error(message: 'The session is gone. Refresh and try again.')
      end

      def session_lease_key
        "secrets_management:ci_variables_migration:retry_duo_session:#{run.id}:#{session_id}"
      end
    end
  end
end
