# frozen_string_literal: true

module Gitlab
  module Database
    module Diagnostics
      module Console
        module Views
          class AutovacuumBacklog < Base
            TABLE_HEADERS = [
              'TABLE', 'DEAD TUPLES', 'VACUUM THRESHOLD', 'VACUUM STATUS', 'LAST VACUUM', 'ANALYZE STATUS',
              'AUTOVACUUM'
            ].freeze

            MIN_DEAD_TUPLES = ActiveSupport::NumberHelper
              .number_to_delimited(Checks::AutovacuumBacklog::MIN_DEAD_TUPLES).freeze

            COUNT = "%<count>s with more than #{MIN_DEAD_TUPLES} dead tuples".freeze
            EMPTY = "No table with more than #{MIN_DEAD_TUPLES} dead tuples is over its vacuum threshold.".freeze
            CAPPED = "Only the #{Checks::AutovacuumBacklog::TABLES_LIMIT} most urgent of these %<count>s tables " \
              'are listed.'.freeze

            NOT_RECORDED_LABEL = 'not recorded'
            NOT_AVAILABLE_LABEL = 'not available'
            NO_THRESHOLD_LABEL = 'threshold is 0'
            DUE_LABEL = 'due'
            NOT_DUE_LABEL = 'not due'
            ENABLED_LABEL = 'enabled'
            DISABLED_LABEL = 'disabled'
            LABEL_WIDTH = 32

            def self.title
              'Autovacuum backlog'
            end

            private

            def print_database(database_name, payload)
              backlog = payload[:autovacuum_backlog] || {}

              tables = backlog[:tables] || []
              tables_count = backlog[:tables_count].to_i

              print_status(database_name, backlog)
              print_findings(backlog[:findings] || [])
              print_context(backlog, tables_count)
              print_tables(tables, tables_count)

              nil
            end

            # @note A crash or a restore zeroes every dead tuple count, and the worker count is one
            #   sample for the whole server, so both are printed above the table that depends on them.
            #   The count of due tables states the result before the reader gets to the table.
            def print_context(backlog, tables_count)
              stats_reset = backlog[:stats_reset]

              printer.key_value('Statistics reset', stats_reset ? stats_reset.utc.iso8601 : NOT_RECORDED_LABEL,
                label_width: LABEL_WIDTH)
              printer.key_value('Autovacuum workers running now', workers(backlog[:workers] || {}),
                label_width: LABEL_WIDTH)
              printer.key_value('Tables over vacuum threshold', format(COUNT, count: delimited(tables_count)),
                label_width: LABEL_WIDTH)
              printer.blank_line

              nil
            end

            def workers(workers)
              "#{workers[:running] || NOT_AVAILABLE_LABEL} of #{workers[:max]}"
            end

            def print_tables(tables, tables_count)
              return printer.detail(EMPTY) if tables.empty?

              printer.table(TABLE_HEADERS, tables.map { |table| table_row(table) })
              printer.detail(format(CAPPED, count: delimited(tables_count))) if tables_count > tables.size

              nil
            end

            def table_row(table)
              [
                "#{table[:schema_name]}.#{table[:table_name]}",
                delimited(table[:dead_tuples]),
                delimited(table[:vacuum_threshold]),
                # the check lists a table only when it is over its vacuum threshold
                status(table[:vacuum_urgency], table[:vacuum_threshold], true),
                last_vacuum(table[:vacuum_age_seconds]),
                status(table[:analyze_urgency], table[:analyze_threshold], table[:analyze_due]),
                table[:autovacuum_enabled] ? ENABLED_LABEL : DISABLED_LABEL
              ]
            end

            # @note The share is the urgency, which the check takes from the threshold before it is
            #   rounded for display and rounds down, so 100% is printed only from the threshold on. A
            #   threshold printed as 0 has no share, so a label is printed in its place.
            def status(urgency, threshold, due)
              share = urgency && threshold.to_i > 0 ? "#{delimited((urgency * 100).round)}%" : NO_THRESHOLD_LABEL

              "#{due ? DUE_LABEL : NOT_DUE_LABEL} (#{share})"
            end

            # @note The age is in seconds, from the newer of the manual and the automatic vacuum. A
            #   missing time can mean never vacuumed or a statistics reset, hence "not recorded".
            def last_vacuum(age)
              return NOT_RECORDED_LABEL unless age

              unit, value = ActiveSupport::Duration.build(age).parts.first || [:seconds, 0]

              "#{value} #{value == 1 ? unit.to_s.singularize : unit} ago"
            end

            def delimited(number)
              ActiveSupport::NumberHelper.number_to_delimited(number)
            end
          end
        end
      end
    end
  end
end
