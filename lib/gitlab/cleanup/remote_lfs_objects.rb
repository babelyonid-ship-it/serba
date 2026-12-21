# frozen_string_literal: true

module Gitlab
  module Cleanup
    class RemoteLfsObjects < RemoteObjectStorage
      extend ::Gitlab::Utils::Override

      # <oid[0,2]>/<oid[2,2]>/<oid[4..]>, e.g.
      # 4e/07/408562bedb8b60ce05c1decfe3ad16b72230967de01f640b7e4729b49fce
      #
      # Anchored at both ends so a prefixed or extra-segment key never shifts the OID.
      FILE_PATH_REGEXP = %r{\A[0-9a-f]{2}/[0-9a-f]{2}/[0-9a-f]{60}\z}
      GRACE_PERIOD = 1.day

      def initialize(logger: nil)
        super(:lfs, ::LfsObject, logger: logger)
      end

      private

      override :expected_file_path_format_regexp
      def expected_file_path_format_regexp
        FILE_PATH_REGEXP
      end

      override :each_orphan_file
      def each_orphan_file(batch_size = BATCH_SIZE)
        cutoff = GRACE_PERIOD.ago

        super do |file|
          # Skip recently uploaded or timestamp-less files to avoid deleting in-flight LFS uploads.
          unless file.last_modified && file.last_modified < cutoff
            logger.info(
              message: 'Skipping a file modified within the grace period',
              file_path: file.key,
              last_modified: file.last_modified
            )
            next
          end

          yield file
        end
      end

      # @note Resolves the whole batch with a single query instead of one EXISTS? per key.
      override :find_tracked_paths
      def find_tracked_paths(file_paths)
        valid_paths, unknown_format = file_paths.partition { |path| valid_file_path_format?(path) }
        return unknown_format if valid_paths.empty?

        paths_by_oid = valid_paths.index_by { |path| path.delete('/') }
        # rubocop:disable CodeReuse/ActiveRecord -- batch pluck in cleanup helper
        tracked_oids = model_class.for_oids(paths_by_oid.keys).pluck(:oid).to_set
        # rubocop:enable CodeReuse/ActiveRecord

        paths_by_oid.each do |oid, path|
          log_file_tracked(file_path: path, is_tracked: tracked_oids.include?(oid), oid: oid)
        end

        # Unrecognized path formats default to "tracked" so unknown layouts are never deleted.
        paths_by_oid.slice(*tracked_oids).values + unknown_format
      end
    end
  end
end
