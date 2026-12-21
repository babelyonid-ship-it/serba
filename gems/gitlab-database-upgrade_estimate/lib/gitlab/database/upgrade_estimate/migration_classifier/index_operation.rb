# frozen_string_literal: true

module Gitlab
  module Database
    module UpgradeEstimate
      class MigrationClassifier
        # One entry of `index_operations`: an index that a helper call builds.
        class IndexOperation
          UNRESOLVED = Source::UNRESOLVED
          OPTION_DEFAULTS = { "using" => "btree", "opclass" => nil, "unique" => false, "where" => nil,
                              "include" => [] }.freeze
          HELPERS_WITH_DEFAULT_NAME = %i[add_concurrent_index add_index].freeze

          def initialize(source, call)
            table, columns, options = call.arguments

            @call = call
            @table = source.resolve(table)
            @column_argument = source.resolve(columns)
            @columns = Array(@column_argument)
            @options = source.resolve_options(options)
          end

          def to_h
            {
              helper: call.name.to_s,
              table: (table if table_resolved?),
              index_name: index_name,
              columns: columns_resolved? ? columns : [],
              expression: expression?,
              using: option("using").to_s.downcase,
              opclass: option("opclass"),
              unique: option("unique"),
              where: where,
              include: Array(option("include")),
              resolved: resolved?,
              conditional: call.conditional
            }
          end

          private

          attr_reader :call, :table, :column_argument, :columns, :options

          def resolved?
            table_resolved? && columns_resolved? && options_resolved?
          end

          def table_resolved?
            table.is_a?(String)
          end

          def columns_resolved?
            columns.any? && columns.all?(String)
          end

          def options_resolved?
            !options.equal?(UNRESOLVED) && OPTION_DEFAULTS.each_key.none? { |key| options[key].equal?(UNRESOLVED) }
          end

          # @note Rails takes a column string with a character outside `\w` as an expression.
          def expression?
            column_argument.is_a?(String) && column_argument.match?(/\W/)
          end

          def option(key)
            return OPTION_DEFAULTS[key] if options.equal?(UNRESOLVED) || options[key].equal?(UNRESOLVED)

            options[key].nil? ? OPTION_DEFAULTS[key] : options[key]
          end

          def where
            condition = option("where")

            condition.strip if condition.is_a?(String)
          end

          def index_name
            return if options.equal?(UNRESOLVED)

            if options["name"].nil?
              default_index_name
            elsif options["name"].is_a?(String)
              options["name"]
            end
          end

          def default_index_name
            return unless HELPERS_WITH_DEFAULT_NAME.include?(call.name) && table_resolved? && columns_resolved?

            # The name Rails gives in `ActiveRecord::Migration[6.1]`, the version GitLab migrations use.
            suffix = expression? ? columns.first.scan(/\w+/).join("_") : columns.join("_and_")

            "index_#{table}_on_#{suffix}"
          end
        end
      end
    end
  end
end
