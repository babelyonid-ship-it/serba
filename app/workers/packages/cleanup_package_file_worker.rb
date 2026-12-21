# frozen_string_literal: true

module Packages
  class CleanupPackageFileWorker
    include ApplicationWorker
    include ::Packages::CleanupArtifactWorker

    data_consistency :sticky
    queue_namespace :package_cleanup
    feature_category :package_registry
    urgency :low
    worker_resource_boundary :unknown
    idempotent!

    delegate :package, :conan_file_metadatum, to: :artifact, private: true
    delegate :recipe_revision, :package_reference, :package_revision, to: :conan_file_metadatum, private: true

    def perform_work
      batched = Feature.enabled?(:packages_cleanup_package_files_in_batches, Feature.current_request)
      log_extra_metadata_on_done(:packages_cleanup_package_files_in_batches, batched)
      return super unless batched

      cleanup_package_files_batch
    end

    def max_running_jobs
      ::Gitlab::CurrentSettings.packages_cleanup_package_file_worker_capacity
    end

    private

    # @note A batch error raises, so the job is not re-enqueued and the cron run is the backoff.
    def cleanup_package_files_batch
      result = ::Packages::CleanupPackageFilesService.new.execute

      log_extra_metadata_on_done(:destroyed_package_files_count, result.payload[:destroyed_ids].size)
      log_extra_metadata_on_done(:destroyed_package_file_ids, result.payload[:destroyed_ids])
      log_extra_metadata_on_done(:error_package_files_count, result.payload[:error_count])
    end

    def before_destroy
      # Load the metadatum into the memory for subsequent operations, since the metadatum is deleted
      # by CASCADE delete when package file is deleted.
      conan_file_metadatum if package.conan?
    end

    def after_destroy
      # Ml::ModelVersion need the package to be able to upload files later
      # Issue https://gitlab.com/gitlab-org/gitlab/-/issues/461322
      return destroy_orphaned_ml_model_package if package.ml_model?

      cleanup_conan_objects if package.conan?

      package.transaction do
        package.destroy if model.for_package_ids(package.id).empty?
      end
    end

    def destroy_orphaned_ml_model_package
      ::Packages::MlModel::DestroyOrphanedPackagesService.new([package.id]).execute
    end

    def model
      Packages::PackageFile
    end

    def next_item
      model.next_pending_destruction(order_by: :id)
    end

    def cleanup_conan_objects
      return unless conan_file_metadatum

      # return early as destroy will trigger the cascading delete
      return if recipe_revision&.orphan? && recipe_revision.destroy
      return if package_reference&.orphan? && package_reference.destroy

      package_revision.destroy if package_revision&.orphan?
    end

    def log_metadata(package_file)
      log_extra_metadata_on_done(:package_file_id, package_file.id)
      log_extra_metadata_on_done(:package_id, package_file.package_id)
    end

    def log_cleanup_item(package_file)
      logger.info(
        structured_payload(
          package_id: package_file.package_id,
          package_file_id: package_file.id
        )
      )
    end
  end
end
