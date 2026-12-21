# frozen_string_literal: true

module Gitlab
  module Encryption
    module DbKeyBaseRotation
      # The tables a `db_key_base` rotation re-encrypts, in the order {Database::DbKeyBaseReencryptionPlannerWorker}
      # enqueues them: sensitive tables first, then tables with encrypted tokens, the others, the files, and
      # {LAST_TABLES}.
      class RotationTables
        # The key family of the rotation, and the first job argument of its operations. See
        # {Gitlab::BackgroundOperation::ReencryptEncryptedColumns::KEY_FAMILIES}.
        KEY_FAMILY = 'db_key_base'

        # Most sensitive first, so that a partial run covers them.
        FIRST_TABLES = %w[
          application_settings
          ci_variables
          ci_group_variables
          ci_instance_variables
          ci_pipeline_schedule_variables
          integrations
          issue_tracker_data
          jira_tracker_data
          zentao_tracker_data
          slack_integrations
          web_hooks
        ].freeze

        # Huge and low value, so they come last.
        LAST_TABLES = %w[ci_job_variables p_ci_pipeline_variables].freeze

        # A job token is only accepted while its build runs, and new builds get the current key, so old
        # tokens age out. Walking billions of builds to find the few that hold one costs far too much.
        SKIPPED_TABLES = %w[p_ci_builds].freeze

        # The groups of tables, in the order they're enqueued. Tokens are credentials, and files are slow.
        GROUP_ORDER = %i[first tokens other_rows files last].freeze

        class << self
          # @raise [ArgumentError] when a table has no column or file encrypted with `db_key_base`, or is skipped
          def in_order(table_names = nil)
            row_tables = Registry.tables.reject { |table| SKIPPED_TABLES.include?(table.name) }
            tables = (row_tables + FileTable.tables).sort_by { |table| sort_key(table) }
            return tables if table_names.nil?

            skipped_names = table_names & SKIPPED_TABLES
            if skipped_names.any?
              raise ArgumentError, "#{skipped_names.join(', ')} is not re-encrypted: its tokens age out"
            end

            unknown_names = table_names - tables.map(&:name)
            if unknown_names.any?
              raise ArgumentError, "No column or file encrypted with db_key_base in #{unknown_names.join(', ')}"
            end

            tables.select { |table| table_names.include?(table.name) }
          end

          private

          def sort_key(table)
            table_group = group(table)
            listed = { first: FIRST_TABLES, files: FileTable::DEFINITIONS.keys, last: LAST_TABLES }
              .fetch(table_group, [])

            [GROUP_ORDER.index(table_group), listed.index(table.name) || 0, table.name]
          end

          def group(table)
            return :files if table.is_a?(FileTable)
            return :first if FIRST_TABLES.include?(table.name)
            return :last if LAST_TABLES.include?(table.name)
            return :tokens if table.encrypted_columns.any?(TokenColumn)

            :other_rows
          end
        end
      end
    end
  end
end
