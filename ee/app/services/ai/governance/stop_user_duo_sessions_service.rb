# frozen_string_literal: true

module Ai
  module Governance
    # Stops the Duo sessions of a user under a top-level group in which an agent acts, or can start to act,
    # without the user. Sessions that wait for the user stay: no agent acts in them until someone continues them.
    # No authorization, email or audit event of its own: the caller checks the Owner and reports the revoke once.
    # The result carries `revoked_count`, the sessions this run stopped, and `failed_count`, the ones still
    # unattended after an error. The error reason is `:stop_incomplete`, or `:already_running` when another
    # run for the user and group outlasted the wait: run again later.
    class StopUserDuoSessionsService
      include Gitlab::Loggable
      include Gitlab::ExclusiveLeaseHelpers
      include Gitlab::Utils::StrongMemoize

      InsideTransactionError = Class.new(StandardError)
      StopRefusedError = Class.new(StandardError)
      # A stop that was rolled back to be sent again. Not reported again: the status service has, and it
      # is no fault of the run or the session.
      StopDeferredError = Class.new(StandardError)

      # One read walks the user's whole session history in the index, so one read should take all of a
      # user's unattended sessions. The group filter looks them up in slices.
      READ_LIMIT = 5_000
      SLICE_SIZE = ApplicationRecord::MAX_PLUCK
      # A session created during a pass is left to the next one, so passes repeat until one finds nothing.
      # The limit keeps a client that creates a session on every pass from holding the job.
      MAX_PASSES = 3
      # Each stop writes an audit event and a system note and enqueues jobs, so a long list is cut short
      # and reported, not left to run into the job's own time limit.
      MAX_RUNTIME = 4.minutes
      # Two runs at once for one user and group would both stop, and audit, the same session. The lease
      # outlives the runtime limit and the count that follows it.
      LEASE_TTL = 10.minutes
      # A short run ahead is waited for, so a repeated request ends as a success with nothing to stop.
      LEASE_RETRIES = 5
      LEASE_SLEEP = 2.seconds
      INCOMPLETE_MESSAGE = 'Not all Duo sessions were stopped'
      ALREADY_RUNNING_MESSAGE = 'Another run is stopping the Duo sessions'

      # @raise [ArgumentError] when the user is not a persisted User or the group not a persisted top-level Group
      def initialize(user:, group:)
        # Without an ID the owner filter would match sessions that have no user, and a subgroup would be
        # compared with the first ancestor of each session and never match.
        unless user.is_a?(::User) && user.persisted? && group.is_a?(::Group) && group.persisted? && group.root?
          raise ArgumentError, 'user must be a persisted User and group a persisted top-level Group'
        end

        @user = user
        @group = group
        @unsaved_ids = Set.new
      end

      # @note Safe to run again: each run stops only what is still unattended. Call it from a background
      #   job: it waits for another run for the same user and group.
      # @raise [InsideTransactionError] when called inside a transaction
      # @raise [StandardError] when the run is incomplete and the sessions left cannot be counted
      def execute
        # A stop enqueues jobs and runs hooks after the commit, which the caller's transaction would hold.
        # The pipelines are on the CI database, so a transaction there counts too.
        raise InsideTransactionError, 'call this outside a transaction' if ::Gitlab::Database.inside_transaction?

        # A replica may not have a session, or its pipeline, that was created a moment ago.
        ::Gitlab::Database::Consistency.with_read_consistency do
          in_lock(lease_key, ttl: LEASE_TTL, retries: LEASE_RETRIES, sleep_sec: LEASE_SLEEP) { stop_all }
        rescue FailedToObtainLockError
          incomplete(0, unattended_count(0), reason: :already_running, message: ALREADY_RUNNING_MESSAGE)
        end
      end

      private

      attr_reader :user, :group

      def stop_all
        stopped_count = 0

        none_left = begin
          # A session whose stop did not save is not tried again, so a pass can find nothing with it left.
          stop_until_none_left { stopped_count += 1 } && @unsaved_ids.empty?
        rescue StandardError => e
          # Rescued so the caller still learns how many sessions were stopped before the failure.
          track(e, revoked_count: stopped_count)
          false
        end

        return success(stopped_count) if none_left

        failed_count = unattended_count(stopped_count)
        # A run that was cut short, or that failed on a read, can still have stopped the last sessions.
        # The count then stands in for the pass that finds nothing.
        return success(stopped_count) if failed_count == 0

        incomplete(stopped_count, failed_count)
      end

      # @note True when a pass found no session; false when passes or time ran out first.
      def stop_until_none_left(&)
        passes = 0

        while passes < MAX_PASSES && !out_of_time?
          return true if stop_pass(&) == 0

          passes += 1
        end

        false
      end

      # @note Returns the sessions found under the group, or nil when time ran out during the pass.
      def stop_pass
        found = 0

        each_slice_of_ids(until_deadline: true) do |ids|
          ids.each do |id|
            break if out_of_time?
            next if @unsaved_ids.include?(id)

            found += 1
            yield if stop(id)
          end
        end

        found unless out_of_time?
      end

      # @note Reads go through all of the user's unattended sessions, the ones in other groups too: a read
      #   full of those must not end the pass.
      def each_slice_of_ids(until_deadline: false)
        before_id = nil

        # Ends by itself: each read starts below the last ID of the read before.
        loop do
          rows = session_model.unattended_rows_for_user(user, limit: READ_LIMIT, before_id: before_id)

          rows.each_slice(SLICE_SIZE) { |slice| yield session_model.row_ids_in_root_namespace(slice, group) }

          break if rows.size < READ_LIMIT || (until_deadline && out_of_time?)

          before_id = rows.last.first
        end

        nil
      end

      # @note A stop that fails is tracked, unless it was rolled back to be sent again, and the run goes on:
      #   the session stays unattended and is counted as failed at the end.
      def stop(id)
        # Read again, so a session that ended since it was read is not tried. One that ends after this
        # read can still be marked stopped.
        session = session_model.find_unattended(id)
        return false unless session

        # Before the stop, so a run that is killed in between finds the session again and repeats both.
        # A session is not stopped with a job that may still run: it stays unattended for the next pass.
        pipelines = pipelines_of(session)
        return false unless pipelines && cancel_pipelines(session, pipelines)

        error = stop_error(session)
        # The saved status decides: the status service can raise after it saved the stop, and can report
        # success for a row that did not save.
        stopped = session_model.stopped_id?(id)

        track(error, workflow_id: id) if error && !error.is_a?(StopDeferredError)
        # A stop reported as done that did not save would write its audit event again on every pass. A
        # stop that raised or was refused is tried again on the next one.
        @unsaved_ids << id unless stopped || error
        stopped
      end

      def stop_error(session)
        # The authorization is skipped only when the session's own user is passed. The Owner's revoke,
        # which the caller checked, is the authority.
        response = ::Ai::DuoWorkflows::UpdateWorkflowStatusService.new(
          workflow: session, status_event: 'stop', current_user: user, skip_authorization: true
        ).execute

        return unless response.error?

        error_class = response.reason == :service_unavailable ? StopDeferredError : StopRefusedError
        error_class.new(response.message)
      rescue StandardError => e
        e
      end

      # @note Nil when the pipelines cannot be read: the caller then leaves the session for the next pass.
      def pipelines_of(session)
        across_organizations { session.associated_pipelines }
      rescue StandardError => e
        track(e, workflow_id: session.id)

        nil
      end

      # @note The cancel queued with the stop runs as the session's user, who may not be allowed to cancel,
      #   for example once removed from the group. The job would then run on with the session's token.
      # @note False when a cancel raised; a pipeline that cannot be cancelled any more is fine.
      def cancel_pipelines(session, pipelines)
        cancelled = pipelines.map do |pipeline|
          across_organizations do
            ::Ci::CancelPipelineService.new(pipeline: pipeline, current_user: nil).force_execute
          end
          true
        rescue StandardError => e
          track(e, workflow_id: session.id, pipeline_id: pipeline.id)
          false
        end

        cancelled.all?
      end

      # @note The sessions are found across organizations, so their pipelines are read and cancelled the
      #   same way: a caller in another isolated organization would otherwise see no pipeline and no job.
      def across_organizations(&)
        ::Gitlab::Database::DataIsolation::ScopeHelper.without_data_isolation(&)
      end

      # @raise [StandardError] when a read fails; tracked first, so what the run stopped is on record
      def unattended_count(stopped_count)
        count = 0
        each_slice_of_ids { |ids| count += ids.size }
        count
      rescue StandardError => e
        track(e, revoked_count: stopped_count)
        raise
      end

      def lease_key
        "ai_governance:stop_user_duo_sessions:user:#{user.id}:group:#{group.id}"
      end

      def session_model
        ::Ai::DuoWorkflows::Workflow
      end

      def out_of_time?
        runtime_limiter.over_time?
      end

      # @note Starts to count at the first check, which the first pass makes once the lease is held.
      def runtime_limiter
        ::Gitlab::Metrics::RuntimeLimiter.new(MAX_RUNTIME)
      end
      strong_memoize_attr :runtime_limiter

      def track(exception, **extra)
        Gitlab::ErrorTracking.track_exception(exception, user_id: user.id, group_id: group.id, **extra)

        nil
      end

      def success(stopped_count)
        Gitlab::AppLogger.info(log_payload('Duo sessions stopped for user', stopped_count, 0))

        ServiceResponse.success(payload: { revoked_count: stopped_count, failed_count: 0 })
      end

      def incomplete(stopped_count, failed_count, reason: :stop_incomplete, message: INCOMPLETE_MESSAGE)
        Gitlab::AppLogger.warn(log_payload("#{message} for user", stopped_count, failed_count))

        ServiceResponse.error(
          message: message,
          reason: reason,
          payload: { revoked_count: stopped_count, failed_count: failed_count }
        )
      end

      def log_payload(message, stopped_count, failed_count)
        build_structured_payload_labkit(
          message: message,
          Labkit::Fields::GL_USER_ID => user.id,
          Labkit::Fields::GL_ROOT_NAMESPACE_ID => group.id,
          revoked_count: stopped_count,
          failed_count: failed_count)
      end
    end
  end
end
