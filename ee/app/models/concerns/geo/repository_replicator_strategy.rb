# frozen_string_literal: true

module Geo
  module RepositoryReplicatorStrategy
    extend ActiveSupport::Concern

    include ::Geo::VerifiableReplicator
    include ::Geo::OrgMigrationRepositoryReplicatorConcern

    included do
      event ::Geo::ReplicatorEvents::EVENT_CREATED
      event ::Geo::ReplicatorEvents::EVENT_DELETED
      event ::Geo::ReplicatorEvents::EVENT_UPDATED
    end

    class_methods do
      # @note Associations that replica_comparison_storage reads, so a batch can preload them.
      def replica_comparison_storage_associations
        []
      end

      def sync_timeout
        ::Geo::FrameworkRepositorySyncService::LEASE_TIMEOUT
      end

      def data_type
        'repository'
      end

      def data_type_title
        'Git'
      end

      def data_type_sort_order
        0
      end

      # Override this to disable git housekeeping
      def housekeeping_enabled?
        true
      end
    end

    # Called by Gitlab::Geo::Replicator#consume
    def consume_event_updated(**_params)
      with_record_not_found_handling do
        next unless in_replicables_for_current_secondary?

        # Race condition mitigation for mutable types.
        #
        # Within an updated event, we know that the source repo has changed. If a
        # sync is currently running, then *this* sync will be deduplicated (exit
        # early due to not being able to take the exclusive lease). In that case,
        # moving the registry to "pending" will block the currently running sync
        # from moving it to "synced". The running sync will then reschedule
        # itself to ensure a sync begins *after* the last known change to the
        # source repo. See `ReplicableRegistry#mark_synced_atomically`.
        #
        # We avoid saving when unpersisted since this should only occur if a
        # resource was just created but not yet replicated. And all saves after
        # the first one will raise the error `ActiveRecord::RecordNotUnique` anyway.
        registry.pending! if registry.persisted? && mutable?

        sync_repository
      end
    end

    # Called by Gitlab::Geo::Replicator#consume
    def consume_event_created(...)
      consume_event_updated(...)
    end

    # Called by Gitlab::Geo::Replicator#consume
    # Keep in mind that in_replicables_for_current_secondary? is not called here
    # This is because delete event should be handled by all the nodes
    # even if they're out of scope
    def consume_event_deleted(**params)
      replicate_destroy(params)
    end

    def replicate_destroy(params)
      Geo::RepositoryRegistryRemovalService.new(self, params).execute
    end

    def sync
      with_record_not_found_handling do
        Geo::FrameworkRepositorySyncService.new(self).execute
      end
    end
    alias_method :sync_repository, :sync # Backwards compatible with old docs, keep at least till 17.6
    alias_method :resync, :sync # Backwards compatible with old docs, keep at least till 17.6

    def enqueue_sync
      reschedule_sync
    end

    def reschedule_sync
      Geo::EventWorker.perform_async(
        replicable_name,
        ::Geo::ReplicatorEvents::EVENT_UPDATED,
        event_params
      )
    end

    # Schedules a verification job after a model record is created/updated
    #
    # Called by Gitlab::Geo::Replicator#geo_handle_after_(create|update)
    def after_verifiable_update(created: false)
      verify_async(created: created) if should_primary_verify_after_save?
    end

    # Called by Geo::FrameworkHousekeepingService#execute
    def before_housekeeping
      # no-op
    end

    # Called by Geo::FrameworkRepositorySyncService#execute_housekeeping
    #
    # Override this if you need to pass a different model instance to
    # the ::Repositories::HousekeepingService.
    #
    # @return [ApplicationRecord] instance
    def housekeeping_model_record
      model_record
    end

    def remote_url
      Gitlab::Geo.primary_node.repository_url(repository)
    end

    def jwt_authentication_header
      ::Gitlab::Geo::RepoSyncRequest.new(
        scope: repository.full_path
      ).authorization
    end

    def deleted_params
      event_params.merge(
        repository_storage: model_record.repository_storage,
        disk_path: model_record.repository.disk_path,
        full_path: model_record.repository.full_path
      )
    end

    # Returns the disk paths (without `.git`) of the repositories this replicator's
    # registry may leave behind once its model record is deleted. They are derived
    # from the model record ID only, because the model record is no longer available.
    #
    # Override this for replicators whose disk path depends only on the record ID.
    #
    # @return [Array<String>] disk paths, empty when they cannot be derived
    def derived_disk_paths
      []
    end

    # @note The storage name that keys PlainGitalyStorageCache. Overridden where `repository_storage`
    #   would cost more queries than the model's own shard.
    def replica_comparison_storage
      model_record.repository_storage
    end

    # @note Verifies now and compares replica checksums regardless of the cooldown, the cache and the current mark.
    #   Returns :agreed, :disagreed, :unimplemented, :incomplete or :timed_out, :in_progress when another comparison
    #   may still be running, or nil when no comparison ran.
    # @raise [Geo::ReplicaChecksumComparisonService::ForcedComparisonUnavailableError]
    def force_replica_comparison
      assert_forced_replica_comparison_available!
      return :in_progress if replica_comparison_in_flight?

      self.forced_comparison = true
      self.forced_comparison_result = nil
      verify

      forced_comparison_result
    ensure
      self.forced_comparison = false
    end

    # @raise [Geo::ReplicaChecksumComparisonService::DisagreementError] when the replicas are known
    #   to disagree, so no single replica's checksum is stored as the repository's checksum
    def calculate_checksum
      agreed_replica_checksum || repository.checksum
    rescue Gitlab::Git::Repository::NoRepository => e
      log_error('Repository cannot be checksummed because it does not exist', e, replicable_params)

      raise
    end

    # Returns whether the Git repository exists
    #
    # Does a hard check because we are doing these checks for replication or
    # verification purposes, so we should not just trust the data in the DB if
    # we don't absolutely have to.
    #
    # @return [Boolean] whether the Git repository exists
    def resource_exists?
      repository.exists?
    end

    # Return whether it's immutable
    #
    # @return [Boolean] whether the replicable is immutable
    def immutable?
      false
    end

    private

    attr_accessor :forced_comparison, :forced_comparison_result

    # @note Returns nil to fall back to a single replica's checksum.
    # @raise [Geo::ReplicaChecksumComparisonService::DisagreementError]
    def agreed_replica_checksum
      return unless ::Gitlab::Geo.primary? && ::Gitlab::Geo.replica_checksum_comparison_enabled?

      state = model_record.verification_state_object
      # Project repository replication v2 uses Geo::ProjectRepositoryState, which has no comparison columns.
      return unless state.respond_to?(:replica_comparison_none?)
      return forced_replica_comparison(state) if forced_comparison
      return if state.replica_comparison_none?
      return plain_gitaly_fallback(state) if plain_gitaly_shortcut?(state)

      claimed = state.claim_replica_comparison!
      # A concurrent verification may have recorded a comparison outcome since this row was loaded.
      state.reload_replica_comparison!
      return if state.replica_comparison_none?
      return replica_comparison_deferred(state) unless claimed

      compare_replica_checksums(state)
    end

    # @note Only suspected rows take the shortcut. A forced comparison expires the cache in its own process only,
    #   so another process's stale entry must not clear a disagreement the force just recorded.
    def plain_gitaly_shortcut?(state)
      state.replica_comparison_suspected? && ::Gitlab::Geo::PlainGitalyStorageCache.cached?(replica_comparison_storage)
    end

    # @raise [Geo::ReplicaChecksumComparisonService::DisagreementError]
    def plain_gitaly_fallback(state)
      return count_replica_comparison_fallback if state.clear_suspected_replica_comparison!

      state.reload_replica_comparison!
      raise_replica_disagreement if state.replica_comparison_disagreement?

      nil
    end

    # @raise [Geo::ReplicaChecksumComparisonService::DisagreementError]
    def forced_replica_comparison(state)
      return forced_claim_lost(state) unless state.claim_replica_comparison!(force: true)

      compare_replica_checksums(state, forced: true)
    end

    # @note A routine comparison claimed the row after the in-flight check, so it may still be running.
    # @raise [Geo::ReplicaChecksumComparisonService::DisagreementError]
    def forced_claim_lost(state)
      self.forced_comparison_result = :in_progress
      state.reload_replica_comparison!
      return if state.replica_comparison_none?

      replica_comparison_deferred(state)
    end

    def replica_comparison_in_flight?
      state = model_record.verification_state_object
      state.reload_replica_comparison!

      state.replica_comparison_in_flight?
    end

    # @raise [Geo::ReplicaChecksumComparisonService::ForcedComparisonUnavailableError]
    def assert_forced_replica_comparison_available!
      unless ::Gitlab::Geo.primary?
        raise ::Geo::ReplicaChecksumComparisonService::ForcedComparisonUnavailableError,
          'Replica checksums can only be compared on the Geo primary site'
      end

      unless ::Gitlab::Geo.replica_checksum_comparison_enabled?
        raise ::Geo::ReplicaChecksumComparisonService::ForcedComparisonUnavailableError,
          'Enable the geo_replica_checksum_comparison feature flag to compare replica checksums'
      end

      return if model_record.verification_state_object.respond_to?(:replica_comparison_none?)

      raise ::Geo::ReplicaChecksumComparisonService::ForcedComparisonUnavailableError,
        'This repository type does not store replica comparison state'
    end

    # @raise [Geo::ReplicaChecksumComparisonService::DisagreementError]
    def replica_comparison_deferred(state)
      raise_replica_disagreement if state.replica_comparison_disagreement?

      count_replica_comparison_fallback
    end

    # @raise [Geo::ReplicaChecksumComparisonService::DisagreementError]
    def compare_replica_checksums(state, forced: false)
      marked = !state.replica_comparison_none?
      response = ::Geo::ReplicaChecksumComparisonService.new(repository, replicable_name: replicable_name).execute
      note_forced_replica_comparison(response) if forced
      return record_replica_agreement(state, response) if response.success?

      case response.reason
      when :disagreed
        state.record_replica_disagreement!
        raise_replica_disagreement
      when :unimplemented
        state.clear_replica_comparison!
        ::Gitlab::Geo::PlainGitalyStorageCache.write(replica_comparison_storage)
      else
        # An observed disagreement never falls back to a single checksum.
        raise_replica_disagreement if state.replica_comparison_disagreement?

        state.record_incomplete_replica_comparison! if marked
      end

      marked ? count_replica_comparison_fallback : nil
    end

    # @note A forced comparison expires the cache for any answer except Unimplemented, which writes it.
    def note_forced_replica_comparison(response)
      self.forced_comparison_result = response.success? ? :agreed : response.reason
      return if forced_comparison_result == :unimplemented

      ::Gitlab::Geo::PlainGitalyStorageCache.expire(replica_comparison_storage)
    end

    def record_replica_agreement(state, response)
      state.record_replica_agreement!

      response.payload[:checksum]
    end

    def count_replica_comparison_fallback
      ::Gitlab::Metrics.counter(
        :geo_replica_checksum_comparison_fallbacks_total,
        'Total number of verifications of a marked repository that stored a single replica checksum'
      ).increment(replicable_name: replicable_name)

      nil
    end

    # @raise [Geo::ReplicaChecksumComparisonService::DisagreementError]
    def raise_replica_disagreement
      raise ::Geo::ReplicaChecksumComparisonService::DisagreementError, 'Replica checksums disagree'
    end

    DerivedContainer = Struct.new(:id)
    private_constant :DerivedContainer

    # Builds a hashed disk path the same way the model's `Storage::Hashed` does
    def hashed_disk_path(prefix, suffix = '')
      "#{::Storage::Hashed.new(DerivedContainer.new(model_record_id), prefix: prefix).disk_path}#{suffix}"
    end
  end
end
