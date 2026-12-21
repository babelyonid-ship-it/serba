# frozen_string_literal: true

module WorkItems
  # Combines a work item's AI session changes into one broadcast per DELAY window. The event carries no data, so
  # dropping the ones in between loses nothing. `until_executing` frees the lock once the job starts, so a change
  # made during or after a run still schedules a new one.
  class BroadcastAiSessionChangeWorker # rubocop:disable Sidekiq/EnforceDatabaseHealthSignalDeferral -- read-only, see below
    # Not deferred on database health signals. This worker only reads, so holding it back relieves no write
    # pressure, and the WAL archive signal stops for hours on most weekdays, which would leave open pages stale.
    include ApplicationWorker

    DELAY = 3.seconds

    data_consistency :delayed
    feature_category :planning_views
    urgency :low
    deduplicate :until_executing, including_scheduled: true
    idempotent!

    def perform(work_item_id)
      work_item = ::WorkItem.find_by_id(work_item_id)
      return unless work_item
      return unless ::Feature.enabled?(:work_items_realtime_ai_sessions, work_item.namespace.root_ancestor)

      ::WorkItems::NamespaceChanges::BroadcastService
        .new(work_item, action: :updated, updated_changes: %w[ai_session])
        .execute
    end
  end
end
