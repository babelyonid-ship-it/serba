# frozen_string_literal: true

module Authn
  module PersonalAccessTokens
    # Revokes every personal access token of a user that still authenticates. Impersonation tokens stay:
    # an administrator creates and holds them, not the user.
    # No authorization, email or audit event here: the caller checks `current_user` and reports the revoke once.
    # The result carries `revoked_count`, the tokens this run revoked, and `failed_count`, the ones that still
    # authenticate when the run ended with an error.
    class RevokeAllForUserService
      include Gitlab::Loggable

      InsideTransactionError = Class.new(StandardError)

      READ_LIMIT = ApplicationRecord::MAX_PLUCK
      BATCH_SIZE = 100
      # The pause batched background migrations take between sub-batches of this size. The rests add up to
      # 1 second per full read, so the service belongs in a background job.
      BATCH_REST = 0.1.seconds
      # A token created during the run is left to the next read, so reads repeat until one finds nothing.
      # The limit keeps a client that creates a token on every read from holding the job.
      MAX_READS = 10
      INCOMPLETE_MESSAGE = 'Not all personal access tokens were revoked'

      # @raise [ArgumentError] when the user is not a persisted User or current_user is missing
      def initialize(user, current_user:)
        # Without an ID the owner filter would look for tokens that have no owner, and the ID of another
        # kind of record would be read as the ID of a user.
        unless user.is_a?(::User) && user.persisted? && current_user
          raise ArgumentError, 'user must be a persisted User and current_user present'
        end

        @user = user
        @current_user = current_user
      end

      # @note Safe to run again: each run revokes only what is still unrevoked. Success means the last read
      #   found no token to revoke; a rotation that was already in flight can still commit a new one after it.
      # @raise [InsideTransactionError] when called inside a transaction
      # @raise [StandardError] when the run is incomplete and the tokens left cannot be counted
      def execute
        # A failed batch would abort the caller's transaction, and the rests would hold its row locks.
        raise InsideTransactionError, 'call this outside a transaction' if ApplicationRecord.inside_transaction?

        # A replica may not have a token that was created a moment ago.
        ::Gitlab::Database::LoadBalancing::SessionMap.current(::PersonalAccessToken.load_balancer).use_primary do
          revoke_all
        end
      end

      private

      attr_reader :user, :current_user

      def revoke_all
        revoked_count = 0

        outcome = begin
          revoke_until_none_left { |count| revoked_count += count } ? :none_left : :reads_exhausted
        rescue StandardError => e
          # Rescued so the caller still learns how many tokens were revoked before the failure.
          track(e, revoked_count: revoked_count)
          :failed
        end

        return success(revoked_count) if outcome == :none_left

        failed_count = revocable_count(revoked_count)
        # The last allowed read can revoke the last tokens. The count then stands in for the read that
        # finds nothing.
        return success(revoked_count) if outcome == :reads_exhausted && failed_count == 0

        incomplete(revoked_count, failed_count)
      end

      # @note Done means a read found nothing. A read whose tokens were all revoked by another process before
      #   the update changed nothing, and proves nothing.
      # @note False when the last allowed read still found tokens.
      def revoke_until_none_left
        MAX_READS.times.any? do
          ids = ::PersonalAccessToken.revocable_ids_for_user(user, limit: READ_LIMIT)

          ids.each_slice(BATCH_SIZE) do |slice|
            yield revoke_slice(slice)
            sleep(BATCH_REST)
          end

          ids.empty?
        end
      end

      # @note A deadlock ends one update, not the run: the next read finds the tokens of the slice again.
      #   A lock wait ends the run at the statement timeout, as any failed update does: `LockWaitTimeout`
      #   is raised only where a lock timeout is set, which GitLab does not do for this update.
      def revoke_slice(ids)
        ::PersonalAccessToken.revoke_unrevoked_for_user(user, ids)
      rescue ActiveRecord::Deadlocked, ActiveRecord::LockWaitTimeout => e
        track(e)
        0
      end

      # @raise [StandardError] when the count fails; tracked first, so what the run revoked is on record
      def revocable_count(revoked_count)
        ::PersonalAccessToken.revocable_count_for_user(user)
      rescue StandardError => e
        track(e, revoked_count: revoked_count)
        raise
      end

      def track(exception, **extra)
        Gitlab::ErrorTracking.track_exception(exception, user_id: user.id, **extra)

        nil
      end

      def success(revoked_count)
        Gitlab::AppLogger.info(log_payload('Personal access tokens revoked for user', revoked_count, 0))

        ServiceResponse.success(payload: { revoked_count: revoked_count, failed_count: 0 })
      end

      # @note An error even when no token is left after a failure: the run has not seen a read that found
      #   nothing.
      def incomplete(revoked_count, failed_count)
        Gitlab::AppLogger.warn(log_payload("#{INCOMPLETE_MESSAGE} for user", revoked_count, failed_count))

        ServiceResponse.error(
          message: INCOMPLETE_MESSAGE,
          reason: :revocation_incomplete,
          payload: { revoked_count: revoked_count, failed_count: failed_count }
        )
      end

      def log_payload(message, revoked_count, failed_count)
        build_structured_payload_labkit(
          message: message,
          Labkit::Fields::GL_USER_ID => user.id,
          revoked_by_user_id: current_user.id,
          revoked_count: revoked_count,
          failed_count: failed_count)
      end
    end
  end
end
