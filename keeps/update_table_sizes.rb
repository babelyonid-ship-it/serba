# frozen_string_literal: true

require_relative 'helpers/reviewer_roulette'
require_relative './helpers/postgres_ai'

module Keeps
  # This is an implementation of ::Gitlab::Housekeeper::Keep.
  # This updates table_size dictionary entries of gitlab databases.
  #
  # You can run it individually with:
  #
  # ```
  # bundle exec gitlab-housekeeper -d -k Keeps::UpdateTableSizes
  # ```
  class UpdateTableSizes < ::Gitlab::Housekeeper::Keep
    include Gitlab::Utils::StrongMemoize

    RUBOCOP_PATH = 'rubocop/rubocop-migrations.yml'

    def recreate_when_closed?
      true
    end

    def each_identified_change
      return unless tables_to_update.any?

      change = ::Gitlab::Housekeeper::Change.new
      change.identifiers = change_identifiers
      change.context = {
        tables_to_update: tables_to_update,
        partitioned_tables: largest_partition_by_table
      }
      yield(change)
    end

    def make_change!(change)
      tables_to_update = change.context[:tables_to_update]
      partitioned_tables = change.context.fetch(:partitioned_tables, {})
      build_change_details(change, tables_to_update, partitioned_tables)
      change.changed_files = []

      tables_to_update.each do |table_name, classification|
        change.changed_files << update_dictionary_file(table_name, classification)
      end

      update_rubocop_migrations_file(tables_to_update)
      change.changed_files << RUBOCOP_PATH

      change
    end

    private

    # Maps each dictionary table to the relation that classifies it:
    #
    #   { classification: 'medium', measured_relation: 'gitlab_partitions_static.foo_12', partitioned: true }
    #
    # For an unpartitioned table the measured relation is the table itself. For a partitioned
    # table it is the largest partition, as the database dictionary defines the size of a
    # partitioned table to be the size of its largest partition.
    def table_sizes
      table_sizes = {}

      database_entries.each do |entry|
        connection = Gitlab::Database.schemas_to_base_models[entry.gitlab_schema]&.first&.connection
        next unless connection
        # Write-locked tables belong to another database, where they may well be non-empty, so
        # classifying them from here would wrongly demote them (see
        # https://gitlab.com/gitlab-org/gitlab/-/issues/526457). Genuinely empty tables (for
        # example, truncated ones) carry no lock trigger and are still reclassified.
        next if table_write_locked?(entry.table_name)

        table_size = fetch_table_size(entry.table_name)
        next unless table_size

        table_sizes[entry.table_name] = table_size
      end

      table_sizes
    end
    strong_memoize_attr :table_sizes

    def table_write_locked?(table_name)
      postgres_ai.table_write_locked?(table_name)
    end

    def fetch_table_size(table_name)
      row = postgres_ai.fetch_postgres_table_size(table_name).first
      return unless row

      {
        classification: row.fetch('classification'),
        measured_relation: row.fetch('identifier'),
        partitioned: Gitlab::Utils.to_boolean(row.fetch('is_partition'))
      }
    end

    def database_entries
      @database_entries ||= Gitlab::Database::Dictionary.entries
    end

    def tables_to_update
      tables_to_update = {}

      database_entries.each do |entry|
        table_size = table_sizes[entry.table_name]

        next if table_size.nil?
        next if entry.table_size == table_size[:classification]
        next if entry.gitlab_schema == 'gitlab_internal'

        tables_to_update[entry.table_name] = table_size[:classification]
      end

      tables_to_update
    end
    strong_memoize_attr :tables_to_update

    def largest_partition_by_table
      tables_to_update.keys.filter_map do |table_name|
        table_size = table_sizes[table_name]
        next unless table_size[:partitioned]

        [table_name, table_size[:measured_relation]]
      end.to_h
    end

    def build_change_details(change, tables_to_update, partitioned_tables)
      change.title = "Update table_size database dictionary entries".truncate(70, omission: '')
      change.changelog_type = 'added'
      change.labels = labels
      change.reviewers = reviewer('maintainer::database')
      change.description = description(tables_to_update, partitioned_tables)
    end

    def description(tables_to_update, partitioned_tables)
      rows = tables_to_update.sort.map do |table_name, classification|
        partition = partitioned_tables[table_name]

        "| `#{table_name}` | `#{classification}` | #{partition ? "`#{partition}`" : '-'} |"
      end

      <<~MARKDOWN
      This MR updates the `table_size` of the following tables in the [database dictionary](https://docs.gitlab.com/development/database/database_dictionary/#schema).

      | Table | Table size | Largest partition |
      | ----- | ---------- | ----------------- |
      #{rows.join("\n")}

      A partitioned table is classified by the size of its largest partition. Verify each classification in the `postgres_table_sizes` view, using the largest partition for partitioned tables.

      Read more about how we classify table sizes in our [documentation](https://docs.gitlab.com/development/database/large_tables_limitations/).
      MARKDOWN
    end

    def update_dictionary_file(table_name, size)
      dictionary_path = File.join('db', 'docs', "#{table_name}.yml")
      dictionary = begin
        YAML.safe_load_file(dictionary_path)
      rescue StandardError
        {}
      end

      dictionary['table_size'] = size
      File.write(dictionary_path, dictionary.to_yaml)

      dictionary_path
    end

    def update_rubocop_migrations_file(table_names)
      yaml_content = load_rubocop_migrations_config

      update_tables_in_config(yaml_content, group_tables_by_classification(table_names))

      File.write(RUBOCOP_PATH, yaml_content.to_yaml)
    end

    def load_rubocop_migrations_config
      @rubocop_migrations_config ||= YAML.load_file(RUBOCOP_PATH)
    end

    def group_tables_by_classification(table_names)
      table_names.group_by { |_k, v| v }.transform_values { |v| v.map(&:first) }
    end

    def update_tables_in_config(config, tables_by_classification)
      large_tables = config['Migration/UpdateLargeTable'].slice('LargeTables', 'OverLimitTables').values.flatten.uniq

      tables_by_classification.each do |size, new_tables|
        rubocop_classification = rubocop_size_classification(size)
        demoted_tables = large_tables & new_tables.map(&:to_sym)

        # At this point, we know if the table was promoted to "large" or "over limit", but we don't know if the table
        # was demoted to "small" or "medium". If that's the case, we must remove the table from rubocop-migrations.yml.
        remove_tables(demoted_tables, config) if !rubocop_classification && demoted_tables.any?

        next unless rubocop_classification

        existing_tables = config.dig('Migration/UpdateLargeTable', rubocop_classification) || []
        updated_tables = merge_and_sort_tables(existing_tables, new_tables)

        config['Migration/UpdateLargeTable'][rubocop_classification] = updated_tables
      end
    end

    def remove_tables(tables, config)
      tables.each do |table_to_remove|
        config['Migration/UpdateLargeTable']['LargeTables'].delete(table_to_remove)
        config['Migration/UpdateLargeTable']['OverLimitTables'].delete(table_to_remove)
      end
    end

    def merge_and_sort_tables(existing_tables, new_tables)
      (existing_tables + new_tables.map(&:to_sym)).uniq.sort
    end

    def rubocop_size_classification(size)
      case size
      when 'large'
        'LargeTables'
      when 'over_limit'
        'OverLimitTables'
      end
    end

    def labels
      [
        'database',
        'backend',
        'group::database frameworks',
        'devops::data stores',
        'section::core platform',
        'maintenance::workflow',
        'type::maintenance',
        'database::review pending',
        'workflow::in review'
      ]
    end

    def change_identifiers
      [self.class.name.demodulize, postgres_ai.host].compact
    end

    def reviewer(role)
      roulette.random_reviewer_for(role)
    end

    def roulette
      Keeps::Helpers::ReviewerRoulette.instance
    end

    def postgres_ai
      @postgres_ai ||= Keeps::Helpers::PostgresAi.new
    end
  end
end
