# frozen_string_literal: true

module EE
  module Packages
    module CleanupPackageFilesService
      extend ::Gitlab::Utils::Override

      private

      # @note delete_all skips the Geo after_destroy callback, so the deleted events are published here with the
      #   same checks as Gitlab::Geo::Replicator#geo_handle_after_destroy and #publish. They are published right
      #   after the delete, so a raise in the later cleanup steps cannot skip them.
      override :remove_objects_and_rows
      def remove_objects_and_rows(package_files)
        return super unless ::Geo::EventStore.can_create_event? && ::Geo::PackageFileReplicator.replication_enabled?

        # Read before super: remove! clears the uploader that deleted_params reads.
        deleted_params = package_files.to_h do |package_file|
          params = with_logged_errors(package_file_id: package_file.id) { package_file.replicator.deleted_params }
          [package_file.id, params]
        end

        # The rows are already deleted, so a publish error must not turn the batch into an error response.
        super.tap do |removed|
          params = deleted_params.values_at(*removed.map(&:id)).compact
          with_logged_errors { ::Geo::PackageFileReplicator.bulk_create_delete_events_async(params) }
        end
      end
    end
  end
end
