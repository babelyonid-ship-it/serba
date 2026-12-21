# frozen_string_literal: true

module Database # rubocop:disable Gitlab/BoundedContexts -- home of the other database maintenance workers
  # Starts the `db_key_base` re-encryption with {DbKeyBaseReencryptionPlannerWorker} once the current key has been
  # seen for {START_DELAY}. The delay covers the first runbook step, when the old key still encrypts, and
  # the rollout of a new key, while some nodes still use the old config.
  class DbKeyBaseReencryptionCronWorker # rubocop:disable Sidekiq/EnforceDatabaseHealthSignalDeferral -- the operations it starts pause on database health signals
    include ApplicationWorker
    include CronjobQueue # rubocop:disable Scalability/CronWorkerContext -- not scoped to a project or namespace

    data_consistency :sticky
    feature_category :cell
    urgency :low
    deduplicate :until_executed
    idempotent!

    START_DELAY = 24.hours

    def perform
      return if Gitlab::Database.read_only?
      return if Gitlab::Encryption::KeyProvider[:db_key_base].decryption_keys.one?

      state = Gitlab::Encryption::DbKeyBaseRotation::RotationState.new(
        Gitlab::BackgroundOperation::ReencryptEncryptedColumns.current_rotation_id,
        key_family: DbKeyBaseReencryptionPlannerWorker::KEY_FAMILY
      )
      return if state.completed?
      return if state.record_first_seen!.after?(START_DELAY.ago)

      # The planner reschedules itself with `nil`, so the same arguments let them deduplicate each other
      DbKeyBaseReencryptionPlannerWorker.perform_async(nil)
    end
  end
end
