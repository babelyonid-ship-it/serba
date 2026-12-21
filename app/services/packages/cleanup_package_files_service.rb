# frozen_string_literal: true

module Packages
  # Destroys a batch of package files pending destruction. Objects are removed from storage
  # before the rows are deleted, so a failure never leaves an object that no row points to.
  class CleanupPackageFilesService
    # Leave headroom for slower object removals before the MAX_RUNTIME deadline.
    BATCH_SIZE = 25
    MAX_RUNTIME = 10.seconds

    def execute
      ids = ::Packages::PackageFile.claim_pending_destruction_ids(limit: BATCH_SIZE)
      return response([]) if ids.empty?

      Gitlab::AppLogger.info(Labkit::Fields::CLASS_NAME => self.class.name, claimed_package_file_ids: ids)

      begin
        destroy_batch(::Packages::PackageFile.id_in(ids).preload_for_destruction.to_a)
      ensure
        # Also runs on errors and Sidekiq::Shutdown. remove! is idempotent, so released files are safe to retry.
        # A failed release leaves the rows in `processing`: https://gitlab.com/gitlab-org/gitlab/-/work_items/639585
        begin
          ::Packages::PackageFile.id_in(ids).processing.update_all(status: :pending_destruction)
        rescue StandardError => e
          Gitlab::ErrorTracking.track_exception(e, class: self.class.name, claimed_package_file_ids: ids)
        end
      end
    end

    private

    def destroy_batch(package_files)
      removed = remove_objects_and_rows(package_files)
      error_count = package_files.count(&:error?)
      return response([], error_count: error_count) if removed.empty?

      with_logged_errors { update_project_statistics(removed) }
      destroy_orphans(removed)

      response(removed.map(&:id), error_count: error_count)
    end

    def remove_objects_and_rows(package_files)
      remove_objects(package_files).tap do |removed|
        # Child rows are deleted by ON DELETE CASCADE foreign keys or by loose foreign keys.
        ::Packages::PackageFile.id_in(removed.map(&:id)).delete_all if removed.any?
      end
    end

    # @note Files not reached before the deadline stay `processing` and are released by #execute.
    def remove_objects(package_files)
      runtime_limiter = Gitlab::Metrics::RuntimeLimiter.new(MAX_RUNTIME)

      package_files.each_with_object([]) do |package_file, removed|
        break removed if runtime_limiter.over_time?

        package_file.file.remove!
        removed << package_file
      rescue StandardError => e
        Gitlab::ErrorTracking.log_exception(e, class: self.class.name, package_file_id: package_file.id)
        package_file.update_column(:status, :error)
      end
    end

    def update_project_statistics(package_files)
      package_files.group_by(&:project).each do |project, files|
        # The project can be gone when it was deleted after the batch was claimed.
        next unless project

        increments = files.filter_map do |file|
          next if file.size.to_i == 0

          Gitlab::Counters::Increment.new(amount: -file.size, ref: file.id)
        end
        next if increments.empty?

        with_logged_errors(project_id: project.id) do
          ProjectStatistics.bulk_increment_statistic(
            project, ::Packages::PackageFile.project_statistics_name, increments
          )
        end
      end
    end

    # @note Each package is handled on its own, so one failure does not strand the rest of the batch.
    def destroy_orphans(package_files)
      package_files.each do |package_file|
        next unless package_file.package.conan?

        with_logged_errors(package_id: package_file.package_id) do
          cleanup_conan_objects(package_file.conan_file_metadatum)
        end
      end

      package_files.map(&:package).uniq(&:id).each do |package|
        with_logged_errors(package_id: package.id) { destroy_orphaned_package(package) }
      end
    end

    def destroy_orphaned_package(package)
      # Ml::ModelVersion needs the package to upload files later
      return destroy_orphaned_ml_model_package(package) if package.ml_model?

      package.transaction do
        package.destroy if ::Packages::PackageFile.for_package_ids(package.id).empty?
      end
    end

    def destroy_orphaned_ml_model_package(package)
      ::Packages::MlModel::DestroyOrphanedPackagesService.new([package.id]).execute
    end

    def cleanup_conan_objects(metadatum)
      return unless metadatum

      # Each destroy cascades to the objects below it, so stop at the first one destroyed.
      return if metadatum.recipe_revision&.orphan? && metadatum.recipe_revision.destroy
      return if metadatum.package_reference&.orphan? && metadatum.package_reference.destroy

      metadatum.package_revision.destroy if metadatum.package_revision&.orphan?
    end

    def with_logged_errors(**context)
      yield
    rescue StandardError => e
      Gitlab::ErrorTracking.log_exception(e, class: self.class.name, **context)
      nil
    end

    def response(destroyed_ids, error_count: 0)
      ServiceResponse.success(payload: { destroyed_ids: destroyed_ids, error_count: error_count })
    end
  end
end

Packages::CleanupPackageFilesService.prepend_mod
