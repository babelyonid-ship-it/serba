# frozen_string_literal: true

module Authn
  module OauthDeviceGrants
    # Deletes the device grants a user approved, so a device that has not collected its token cannot.
    # Run it before the user's OAuth tokens are revoked: a device that collected first has a token by
    # then, and that revoke finds it. No authorization, email or audit event here: the caller owns those.
    class RevokeAllForUserService
      include Gitlab::Loggable

      InsideTransactionError = Class.new(StandardError)

      INCOMPLETE_MESSAGE = 'Not all device grants were revoked'

      # @note `revoked_by` is only written to the log.
      # @raise [ArgumentError] when either is not a persisted user
      def initialize(user, revoked_by:)
        # Checked here as well as in the model, so a wrong argument fails when the service is built. The
        # model never sees `revoked_by`.
        unless [user, revoked_by].all? { |given| given.is_a?(::User) && given.persisted? }
          raise ArgumentError, 'user and revoked_by must be persisted Users'
        end

        @user = user
        @revoked_by = revoked_by
      end

      # @note Safe to run again. A device the user approves during or after the run is not covered: the run
      #   does not end the user's web session.
      def execute
        # In a caller's transaction a rollback would undo a delete already reported as done, and a failed
        # delete would abort it, so the count of what is left would fail too.
        raise InsideTransactionError, 'call this outside a transaction' if ApplicationRecord.inside_transaction?

        revoked_count = delete_grants

        revoked_count ? success(revoked_count) : incomplete(grants_left)
      end

      private

      attr_reader :user, :revoked_by

      # @note Returns nil when the delete failed. Only a database error counts as a failed delete: any
      #   other error is a bug and is raised.
      def delete_grants
        grant_model.delete_approved_by(user)
      rescue ActiveRecord::ActiveRecordError => e
        track(e)
        nil
      end

      def grants_left
        grant_model.count_approved_by(user)
      rescue ActiveRecord::ActiveRecordError => e
        # Tracked before it is raised, so the failed delete and the failed count are both on record.
        track(e)
        raise
      end

      def grant_model
        ::Doorkeeper::DeviceAuthorizationGrant::DeviceGrant
      end

      def track(exception)
        Gitlab::ErrorTracking.track_exception(exception, user_id: user.id)
      end

      def success(revoked_count)
        Gitlab::AppLogger.info(log_payload('Device grants revoked for user', revoked_count, 0))

        ServiceResponse.success(payload: { revoked_count: revoked_count, failed_count: 0 })
      end

      # @note An error even when no grant is left: a delete that failed has not shown that none was there.
      def incomplete(failed_count)
        Gitlab::AppLogger.warn(log_payload("#{INCOMPLETE_MESSAGE} for user", 0, failed_count))

        ServiceResponse.error(
          message: INCOMPLETE_MESSAGE,
          reason: :revocation_incomplete,
          payload: { revoked_count: 0, failed_count: failed_count }
        )
      end

      def log_payload(message, revoked_count, failed_count)
        build_structured_payload_labkit(
          message: message,
          Labkit::Fields::GL_USER_ID => user.id,
          revoked_by_user_id: revoked_by.id,
          revoked_count: revoked_count,
          failed_count: failed_count)
      end
    end
  end
end
