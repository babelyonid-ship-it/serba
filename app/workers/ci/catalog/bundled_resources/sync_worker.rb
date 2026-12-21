# frozen_string_literal: true

module Ci
  module Catalog
    module BundledResources
      class SyncWorker
        include ApplicationWorker
        include CronjobQueue # rubocop: disable Scalability/CronWorkerContext -- syncs cell-local rows that belong to no organization

        feature_category :pipeline_composition

        data_consistency :sticky
        urgency :low
        worker_has_external_dependencies!
        idempotent!
        deduplicate :until_executed
        concurrency_limit -> { 1 }
        defer_on_database_health_signal :gitlab_main_cell_local,
          %i[catalog_bundled_resources catalog_bundled_resource_versions catalog_bundled_resource_components],
          1.minute

        def perform
          return unless Feature.enabled?(:ci_catalog_bundled_components_sync, :instance)

          result = SyncService.new.execute

          log_hash_metadata_on_done(status: result.status, reason: result.reason, **result.payload)
        end
      end
    end
  end
end
