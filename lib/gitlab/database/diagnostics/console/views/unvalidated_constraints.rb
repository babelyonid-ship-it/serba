# frozen_string_literal: true

module Gitlab
  module Database
    module Diagnostics
      module Console
        module Views
          class UnvalidatedConstraints < Base
            HEADERS = %w[TABLE CONSTRAINT DEFINITION STATUS].freeze
            CAPPED = "Only the first #{Checks::UnvalidatedConstraints::CONSTRAINTS_LIMIT} constraints are " \
              'listed. The findings count every constraint.'.freeze

            CHECKED = 'Constraints checked: %<count>s'

            STATUS_LABELS = {
              Checks::UnvalidatedConstraints::VIOLATED => 'violated',
              Checks::UnvalidatedConstraints::NOT_CHECKED => 'not checked'
            }.freeze

            def self.title
              'Unvalidated constraints'
            end

            def self.collector
              UnvalidatedConstraintsInformation
            end

            private

            def print_database(database_name, payload)
              print_status(database_name, payload)
              printer.detail(format(CHECKED, count: payload[:checked_count]))
              print_findings(payload[:findings] || [])
              print_constraints(payload[:constraints] || [], payload[:constraints_capped])
            end

            def print_constraints(constraints, capped)
              return if constraints.empty?

              printer.table(HEADERS, constraints.map { |constraint| constraint_row(constraint) })
              printer.detail(CAPPED) if capped
            end

            def constraint_row(constraint)
              [
                "#{constraint[:schema_name]}.#{constraint[:table_name]}",
                constraint[:constraint_name],
                constraint[:definition],
                STATUS_LABELS.fetch(constraint[:status])
              ]
            end
          end
        end
      end
    end
  end
end
