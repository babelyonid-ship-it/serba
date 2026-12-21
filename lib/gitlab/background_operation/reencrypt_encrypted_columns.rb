# frozen_string_literal: true

module Gitlab
  module BackgroundOperation
    # Re-encrypts with the current key of a key family the rows of a table that an older key encrypted.
    # There's one operation per table of {Gitlab::Encryption::DbKeyBaseRotation::Registry}. Its job arguments
    # are `[key_family, rotation_id]` for the first pass, and `[key_family, rotation_id, 'verify', number]` for a
    # verification pass. `rotation_id` is {.current_rotation_id}, which gives each rotation its own operations.
    #
    # `key_family` is one of {KEY_FAMILIES}. Each family is rotated on its own, so that rotating one doesn't
    # rescan the tables of another. `db_key_base` is the only one so far.
    #
    # A new operation of a rotation starts after the highest cursor of the last one, even when it failed,
    # so the rows it missed are left to the verification pass, which starts from the table's beginning.
    #
    # The cursor is set per class, so this class batches the tables keyed on `id`, and its subclasses
    # the tables keyed on another column.
    class ReencryptEncryptedColumns < BaseOperationWorker
      JOB_CLASS_NAMES = {
        'id' => 'ReencryptEncryptedColumns',
        'project_id' => 'ReencryptEncryptedColumnsByProjectId',
        'user_id' => 'ReencryptEncryptedColumnsByUserId'
      }.freeze
      FILES_JOB_CLASS_NAME = 'ReencryptEncryptedFiles'
      # Every job class of a rotation, rows and files
      ALL_JOB_CLASS_NAMES = [*JOB_CLASS_NAMES.values, FILES_JOB_CLASS_NAME].freeze

      # The re-encrypted rows are the affected rows of `operation_name`
      OTHER_OUTCOMES = %i[skipped conflict error].freeze

      operation_name :update_all
      feature_category :cell
      cursor :id
      job_arguments :key_family, :rotation_id, :pass_type, :pass_number

      RotationMismatchError = Class.new(StandardError)

      # The key families whose rotations the operations run
      KEY_FAMILIES = %w[db_key_base].freeze

      ROTATION_ID_LABEL = 'gitlab:db_key_base_rotation:v1'
      # OWASP's PBKDF2-HMAC-SHA256 figure: the ID is logged, and an operator may set a weak key
      ROTATION_ID_ITERATIONS = 600_000

      # Derived from every configured key, in order, so removing a retired key starts a new rotation.
      # `Key#id` has only 16 bits and names the current key alone.
      #
      # @return [String]
      def self.current_rotation_id
        secrets = Gitlab::Encryption::KeyProvider[:db_key_base].decryption_keys.map do |key|
          [key.secret.bytesize].pack('N') + key.secret.b
        end

        OpenSSL::KDF.pbkdf2_hmac(secrets.join, salt: ROTATION_ID_LABEL, iterations: ROTATION_ID_ITERATIONS,
          length: 8, hash: 'sha256').unpack1('H*')
      end

      # @param table [Gitlab::Encryption::DbKeyBaseRotation::Table, Gitlab::Encryption::DbKeyBaseRotation::FileTable]
      # @return [String] the name of the class that re-encrypts the table, to enqueue. For rows, its cursor
      #   is the table's primary key.
      def self.job_class_name(table)
        return FILES_JOB_CLASS_NAME if table.is_a?(Gitlab::Encryption::DbKeyBaseRotation::FileTable)

        JOB_CLASS_NAMES.fetch(table.key_columns.first)
      end

      # @note Recorded in {Gitlab::Encryption::DbKeyBaseRotation::RotationState}, so that the planner doesn't enqueue
      #   a finished pass again once the operation's partition is detached.
      def self.operation_completed(worker)
        key_family, rotation_id, _pass_type, pass_number = worker.job_arguments
        pass_number ||= 0
        state = Gitlab::Encryption::DbKeyBaseRotation::RotationState.new(rotation_id, key_family: key_family)

        if worker.finished?
          state.pass_finished!(worker.table_name, pass_number)
        elsif pass_number > 0
          # The planner does the same when it sees the failed operation: its range was left behind
          state.found_rows!(worker.table_name, pass_number)
        end
      end

      def perform
        check_rotation!

        reencryptor = build_reencryptor
        counts = Gitlab::Encryption::DbKeyBaseRotation::TableReencryptor::Counts.zero

        each_sub_batch do |sub_batch|
          sub_batch_counts = reencryptor.reencrypt(cursor_range(sub_batch, table.key_columns))
          counts += sub_batch_counts
          record_other_outcomes(sub_batch_counts)
          record_found_rows(sub_batch_counts)

          sub_batch_counts.reencrypted
        end

        log_counts(counts)
      end

      private

      # A node with other keys, such as a stale config, would skip or miss rows. The framework retries a
      # failed job at most 3 times, after the last batch, so every node must have the keys before enqueuing.
      def check_rotation!
        raise ArgumentError, "Unknown key family: #{key_family.inspect}" unless KEY_FAMILIES.include?(key_family)

        current_id = self.class.current_rotation_id
        return if current_id == rotation_id

        raise RotationMismatchError, "the current db_key_base rotation is #{current_id}, not #{rotation_id}"
      end

      # @note Overridden for files, so that every operation of a rotation shares {#perform}
      # @return [Gitlab::Encryption::DbKeyBaseRotation::TableReencryptor]
      def build_reencryptor
        Gitlab::Encryption::DbKeyBaseRotation::TableReencryptor.new(table)
      end

      def table
        @table ||= Gitlab::Encryption::DbKeyBaseRotation::Registry.tables
          .find { |table| table.name == batch_table.to_s }
          .tap { |table| check_table!(table) }
      end

      # Reads use the operation's connection, writes the model's. On another database, the read would find
      # the locked, empty copy of the table. With another cursor, {#cursor_range} could be reversed. Either
      # way, the job would succeed without re-encrypting anything.
      def check_table!(table)
        raise ArgumentError, "#{batch_table} has no column encrypted with db_key_base" unless table

        schema = Gitlab::Database::GitlabSchema.table_schema!(batch_table.to_s)
        unless Gitlab::Database.gitlab_schemas_for_connection(connection).include?(schema)
          raise ArgumentError, "#{batch_table} is in #{schema}, which the " \
            "#{Gitlab::Database.db_config_name(connection)} database does not serve"
        end

        return if self.class.cursor_columns.map(&:to_s) == [table.key_columns.first]

        raise ArgumentError, "#{batch_table} is keyed on #{table.key_columns.first}, not on " \
          "#{self.class.cursor_columns.join(', ')}; enqueue #{self.class.job_class_name(table)}"
      end

      # With a composite primary key, the rest of the key holds the partition key of a partitioned table, so
      # the read is narrowed to the sub-batch's cursor range and partitions, and pruned.
      # rubocop:disable CodeReuse/ActiveRecord -- generic over every table with encrypted columns
      def cursor_range(sub_batch, key_columns)
        return sub_batch if key_columns.one?

        rows = sub_batch.pluck(*key_columns).map { |row| Array.wrap(row) }
        return sub_batch.none if rows.empty?

        cursor_values, *other_values = rows.transpose
        conditions = { key_columns.first => cursor_values.first..cursor_values.last }
        key_columns.drop(1).zip(other_values) { |column, values| conditions[column] = values.uniq }

        sub_batch.unscope(:order, :limit).where(conditions)
      end
      # rubocop:enable CodeReuse/ActiveRecord

      # @note A verification pass that finds rows can't be the last. Recorded as they're found, since a
      #   failed attempt's rows are skipped on retry. A value that no key decrypts isn't a find: another pass
      #   can't change it. A rejected value is recorded apart: it may still be on the old key, but another pass
      #   would fail the same way. {#log_counts} reports both.
      # @see Gitlab::Encryption::DbKeyBaseRotation::TableReencryptor::Counts
      def record_found_rows(counts)
        return if pass_number.nil?

        if !@found_rows && (counts.reencrypted > 0 || counts.conflict > 0)
          rotation_state.found_rows!(batch_table.to_s, pass_number)
          @found_rows = true
        end

        return if @rejected_rows || counts.rejected == 0

        rotation_state.rejected_rows!(batch_table.to_s, pass_number)
        @rejected_rows = true
      end

      def rotation_state
        @rotation_state ||=
          Gitlab::Encryption::DbKeyBaseRotation::RotationState.new(rotation_id, key_family: key_family)
      end

      # Kept in the job metrics next to the affected rows, where the status task reads them
      def record_other_outcomes(counts)
        OTHER_OUTCOMES.each do |outcome|
          (batch_metrics.affected_rows[outcome] ||= []) << counts[outcome]
        end
      end

      # The job metrics already hold the counts, so only jobs with rows left behind are logged
      def log_counts(counts)
        return if counts.conflict == 0 && counts.error == 0

        Gitlab::AppLogger.info(
          Labkit::Fields::CLASS_NAME => self.class.name,
          Labkit::Fields::LOG_MESSAGE => 'db_key_base_reencryption_rows_left',
          table_name: batch_table.to_s,
          key_family: key_family,
          rotation_id: rotation_id,
          reencrypted_count: counts.reencrypted,
          skipped_count: counts.skipped,
          conflict_count: counts.conflict,
          error_count: counts.error,
          rejected_count: counts.rejected
        )
      end
    end
  end
end
