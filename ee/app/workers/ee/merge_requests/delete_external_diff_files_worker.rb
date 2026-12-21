# frozen_string_literal: true

module EE
  module MergeRequests
    module DeleteExternalDiffFilesWorker
      extend ActiveSupport::Concern

      class_methods do
        extend ::Gitlab::Utils::Override

        override :enqueue
        def enqueue(rows)
          super

          return if rows.blank? || !::Geo::EventStore.can_create_event?

          rows.each_slice(self::BATCH_SIZE) do |batch|
            ::Geo::MergeRequestDiffReplicator.bulk_create_delete_events_async(
              batch.map { |row| ::MergeRequestDiff.from_external_diff_attributes(row).replicator.deleted_params }
            )
          end
        end
      end
    end
  end
end
