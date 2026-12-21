# frozen_string_literal: true

module Gitlab
  module Geo
    module BulkRegistryMark
      # Compares one data type's registries on this secondary with a bucket listing and the
      # primary's verification state, and marks the rows that match as synced and verified.
      #
      # A row is marked only when all of these hold:
      # - the registry row is pending and brand new (`brand_new_pending`)
      # - the model record was created before the cutoff, so a record created on the other site
      #   after the failover started, which may reuse an id, is left to the normal sync
      # - the file is in object storage and its key is in the listing
      # - the primary verified the record, and its checksum equals the listed size
      # - for job artifacts, the size column equals the listed size
      #
      # With write, the marker first creates the registry rows Geo has not created yet for the given
      # records, as Geo::Secondary::RegistryConsistencyWorker would, so they are checked and marked in
      # the same pass. The worker creates at most one batch of rows per data type every few seconds,
      # which takes days for a site with many millions of files. A created row that does not match
      # stays pending for the normal sync, as it would after the worker created it.
      #
      # The registries are in the Geo tracking database and the primary state is in the main or
      # CI database, so one UPDATE cannot check both. The UPDATE carries the primary checksum it
      # compared and rechecks the registry side (pending and brand new). After the UPDATE the
      # primary state is read again, and any written row whose primary state changed in between
      # is put back to pending with `resync`, so the normal sync handles it.
      # rubocop: disable CodeReuse/ActiveRecord -- a bulk tool across the registry, model and state tables of
      # several data types; the queries only make sense together, so they stay in this class
      class Marker
        COUNTERS = %i[
          planned_ids created_rows not_replicable no_registry_row not_eligible
          candidate_rows not_found_or_after_cutoff not_in_object_storage no_blob_path not_listed
          size_differs primary_not_verified checksum_differs matched updated reset_after_recheck
        ].freeze

        Error = Class.new(StandardError)

        # Errors that pass when the batch is tried again: a statement on the secondary's read replica cancelled by a
        # recovery conflict (SerializationFailure), or a deadlock with another writer such as
        # Geo::Secondary::RegistryConsistencyWorker.
        TRANSIENT_ERRORS = [ActiveRecord::SerializationFailure, ActiveRecord::Deadlocked].freeze
        MAX_ATTEMPTS = 3
        RETRY_DELAY = 5.seconds

        attr_reader :counters

        # @param [String] data_type a key of BulkRegistryMark::DATA_TYPES
        # @param [Time] cutoff only records created before this time are marked
        # @param [Boolean] write update the matched rows; read only when false
        # @param [Boolean] match_all_rows read only: evaluate every row, not only brand new ones
        def initialize(data_type:, cutoff:, write: false, match_all_rows: false)
          if write && match_all_rows
            raise ArgumentError, 'match_all_rows is read-only and cannot be combined with write'
          end

          definition = BulkRegistryMark::DATA_TYPES.fetch(data_type)
          @replicator_class = definition[:replicator].constantize
          @size_column = definition[:size_column]
          @cutoff = cutoff
          @write = write
          @match_all_rows = match_all_rows
          @counters = COUNTERS.index_with(0)
        end

        # @note `updated` counts every row the UPDATE wrote, including the rows later put back by
        #   `reset_after_recheck`.
        # @raise [Error] when a row whose primary state changed could not be reset or rechecked
        # @note A batch that hits one of TRANSIENT_ERRORS is tried up to MAX_ATTEMPTS times in total. Each attempt
        #   starts with the counters from before the batch, except `created_rows`: that insert is committed.
        def mark(model_ids, listing)
          with_transient_retry(restore_counters: true) { mark_batch(model_ids, listing) }

          counters
        end

        private

        attr_reader :replicator_class, :size_column, :cutoff, :write, :match_all_rows

        def mark_batch(model_ids, listing)
          create_missing_rows(model_ids) if write

          candidates = candidate_registry_ids(model_ids)
          count_planned(model_ids, candidates)
          counters[:candidate_rows] += candidates.size
          return if candidates.empty?

          matches = matching_rows(candidates, listing)
          counters[:matched] += matches.size

          write_matches(matches) if write && matches.any?
        end

        def with_transient_retry(restore_counters: false)
          attempt = 1

          begin
            saved = counters.dup if restore_counters
            yield
          rescue *TRANSIENT_ERRORS => e
            raise if attempt >= MAX_ATTEMPTS

            Gitlab::Geo::Logger.warn(
              Labkit::Fields::CLASS_NAME => self.class.name,
              Labkit::Fields::ERROR_TYPE => e.class.name,
              message: 'Retrying after a transient database error',
              attempt: attempt,
              registry_class: registry_class.name
            )

            counters.replace(saved.merge(created_rows: counters[:created_rows])) if restore_counters
            sleep(RETRY_DELAY * attempt)
            attempt += 1
            retry
          end
        end

        def registry_class
          replicator_class.registry_class
        end

        def model
          replicator_class.model
        end

        def foreign_key
          registry_class.model_foreign_key
        end

        def eligible_registries
          registry_class.pending.brand_new_pending
        end

        # @note Skips duplicates, so a row the consistency worker created meanwhile is left as it is.
        #   Creates rows only for records Geo replicates to this site, with the scope the worker uses.
        def create_missing_rows(model_ids)
          missing = model_ids - registry_class.where(foreign_key => model_ids).pluck(foreign_key)
          return if missing.empty?

          replicable = replicable_records(missing).pluck(model.primary_key)
          return if replicable.empty?

          counters[:created_rows] += registry_class.insert_for_model_ids(replicable).size
        end

        # @note A planned id that is not a candidate has a row Geo already synced, failed or started, has no
        #   registry row yet because the consistency worker has not created it (only in a read only run), or
        #   is a record Geo does not replicate to this site.
        def count_planned(model_ids, candidates)
          counters[:planned_ids] += model_ids.size
          missing = model_ids - candidates.keys
          return if missing.empty?

          with_row = match_all_rows ? [] : registry_class.where(foreign_key => missing).pluck(foreign_key)
          counters[:not_eligible] += with_row.size

          without_row = missing - with_row
          return if without_row.empty?

          # A write run has already created a row for each replicable id, so the ids still without one are
          # records Geo does not replicate to this site and the model table is not read again
          if write
            counters[:not_replicable] += without_row.size
            return
          end

          # Records Geo does not replicate to this site never get a registry, for example merge request diffs
          # stored in the database or cleaned by DeleteDiffFilesWorker, so a rerun would not change them
          replicable = model.replicables_for_current_secondary(without_row).pluck(model.primary_key).size
          counters[:no_registry_row] += replicable
          counters[:not_replicable] += without_row.size - replicable
        end

        # @return [Hash{Integer => Integer}] model id => registry id
        def candidate_registry_ids(model_ids)
          scope = match_all_rows ? registry_class.all : eligible_registries
          scope.where(foreign_key => model_ids).pluck(foreign_key, :id).to_h
        end

        # @note The scope Geo uses for records that belong on this secondary (available replicables, object storage
        #   and selective sync). None of the DATA_TYPES replicators needs blob_location_preloads.
        # @param [Array<Integer>] model_ids not empty: the scopes drop the id filter for an empty list
        def replicable_records(model_ids)
          model.replicables_for_current_secondary(model_ids)
        end

        # @return [Array<Hash>] { registry_id:, model_id:, checksum:, blob_path:, uploader_class: }
        def matching_rows(candidates, listing)
          records = replicable_records(candidates.keys).where(model.arel_table[:created_at].lt(cutoff))
          primary = primary_states(candidates.keys)
          found = 0

          matches = records.filter_map do |record|
            found += 1
            match_row(record, candidates.fetch(record.id), listing, primary[record.id])
          end

          counters[:not_found_or_after_cutoff] += candidates.size - found
          matches
        end

        def match_row(record, registry_id, listing, primary)
          replicator = replicator_class.new(model_record: record)
          return count(:not_in_object_storage) if replicator.carrierwave_uploader.file_storage?

          location = replicator.registry_blob_location
          return count(:no_blob_path) unless location[:blob_path]

          size = listing[location[:blob_path]]
          return count(:not_listed) if size.nil?
          return count(:size_differs) if size_column && record[size_column] != size
          return count(:primary_not_verified) unless primary&.fetch(:verified)

          # The checksum the primary records for a file in object storage: its size, as Geo
          # formats it (EE::GeoHelper#format_file_size_for_checksum)
          checksum = replicator.format_file_size_for_checksum(size.to_s)
          return count(:checksum_differs) unless primary[:checksum] == checksum.b

          location.merge(registry_id: registry_id, model_id: record.id, checksum: checksum)
        end

        # @return [Hash{Integer => Hash}] model id => { verified:, checksum: }
        def primary_states(model_ids)
          state_class = model.verification_state_table_class
          key = model.verification_state_model_key
          succeeded = model.verification_state_value(:verification_succeeded)

          # The state tables have no sha_attribute: the primary stores the checksum string itself
          # ("0175" as the bytes 30 31 37 35), not the bytes it encodes as hex, as the registries do
          state_class.where(key => model_ids)
            .pluck(key, :verification_state, :verification_checksum)
            .to_h { |id, state, checksum| [id, { verified: state == succeeded, checksum: checksum&.b }] }
        end

        def write_matches(matches)
          written = update_rows(matches)
          counters[:updated] += written.size
          written_matches = matches.select { |match| written.include?(match[:registry_id]) }

          # The UPDATE is committed, so a retry of the whole batch would no longer find these rows brand new and
          # would skip their recheck. The recheck is retried on its own; if it keeps failing, the rows go back to
          # the sync, which writes only to the tracking database.
          begin
            with_transient_retry { reset_changed_rows(written_matches) }
          rescue *TRANSIENT_ERRORS => e
            send_back_unchecked(written_matches, e)
          end
        end

        # @raise [Error] always. A transient error while sending the rows back raises Error too, so it cannot reach
        #   the batch retry in mark, which would skip the recheck of these committed rows.
        def send_back_unchecked(written_matches, recheck_error)
          registry_ids = written_matches.pluck(:registry_id)
          message = "Could not recheck the primary state of #{registry_ids.size} registries after writing " \
            "them (#{recheck_error.class})"

          begin
            failed = send_back(registry_ids)
          rescue *TRANSIENT_ERRORS => e
            raise Error, "#{message} and could not send them back to the sync (#{e.class}); " \
              "resync registries #{registry_ids.join(', ')} before trusting this run"
          end

          message += ", so #{registry_ids.size - failed.size} were sent back to the sync"
          message += "; could not reset registries #{failed.map(&:id).join(', ')}" if failed.any?
          raise Error, message
        end

        # @return [Set<Integer>] ids of the registry rows the UPDATE changed
        def update_rows(matches)
          connection = registry_class.connection
          table = registry_class.quoted_table_name
          # Only upload registries have uploader_class, and DATA_TYPES has none
          location_columns = %w[blob_path]

          values = matches.map do |match|
            row = [Integer(match[:registry_id]), connection.quote(match[:checksum])] +
              location_columns.map { |column| connection.quote(match[column.to_sym]) }
            "(#{row.join(', ')})"
          end

          constant = registry_class.synced_and_verified_attributes(verification_checksum: nil, time: Time.current)
            .except(:verification_checksum)
          assignments = [
            registry_class.sanitize_sql_for_assignment(constant),
            "verification_checksum = decode(matches.checksum, 'hex')",
            *location_columns.map { |column| "#{column} = matches.#{column}" }
          ].join(', ')

          # FOR UPDATE makes PostgreSQL check the conditions again on a row another transaction changed in the
          # meantime, for example a sync worker that started the download, so such a row is left out
          eligible = eligible_registries.where(id: matches.pluck(:registry_id)).select(:id).lock

          result = connection.exec_query(<<~SQL, "#{registry_class.name} bulk mark synced and verified")
            UPDATE #{table}
            SET #{assignments}
            FROM (VALUES #{values.join(', ')}) AS matches(id, checksum, #{location_columns.join(', ')})
            WHERE #{table}.id = matches.id AND #{table}.id IN (#{eligible.to_sql})
            RETURNING #{table}.id
          SQL

          result.rows.to_set(&:first)
        end

        # @note The primary may have changed a record between the first read and the UPDATE, so this
        #   reads the primary state again and sends the rows that no longer match back to the sync.
        # @param [Array<Hash>] written the matches the UPDATE changed
        def reset_changed_rows(written)
          primary = primary_states(written.pluck(:model_id))
          changed = written.reject do |match|
            state = primary[match[:model_id]]
            state && state[:verified] && state[:checksum] == match[:checksum]
          end
          return if changed.empty?

          failed = send_back(changed.pluck(:registry_id))
          return if failed.empty?

          raise Error, "Could not reset registries #{failed.map(&:id).join(', ')} after their primary state changed; " \
            'resync them before trusting this run'
        end

        # @note Skips rows already pending, which an earlier attempt of the recheck may have reset. Returns the rows
        #   that could not be reset.
        def send_back(registry_ids)
          registries = registry_class.id_in(registry_ids).reject(&:pending?)
          failed = registries.reject(&:resync)
          counters[:reset_after_recheck] += registries.size - failed.size
          failed
        end

        def count(counter)
          counters[counter] += 1
          nil
        end
      end
      # rubocop: enable CodeReuse/ActiveRecord
    end
  end
end
