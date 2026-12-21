# frozen_string_literal: true

require_relative "migration_classifier/source"
require_relative "migration_classifier/call_walker"
require_relative "migration_classifier/index_operation"

module Gitlab
  module Database
    module UpgradeEstimate
      # Returns the manifest entry of one migration file. It reads the file as a syntax tree and never
      # loads or runs the migration. The entry has the index builds of INDEX_HELPERS only so far:
      # https://gitlab.com/gitlab-org/gitlab/-/work_items/645153
      class MigrationClassifier
        Error = Class.new(StandardError)
        ParseError = Class.new(Error)

        KINDS = { "migrate" => "regular", "post_migrate" => "post_deploy" }.freeze
        INDEX_HELPERS = %i[add_concurrent_index add_concurrent_partitioned_index add_index].freeze

        def initialize(path)
          @path = path
        end

        def classify
          source = Source.new(path)

          {
            version: File.basename(path)[/\A\d+/],
            name: source.class_name,
            kind: kind,
            milestone: source.class_call_value(:milestone),
            gitlab_schema: source.class_call_value(:restrict_gitlab_migration, option: "gitlab_schema"),
            index_operations: index_operations(source)
          }
        end

        private

        attr_reader :path

        def kind
          directory = File.basename(File.dirname(path))

          KINDS.fetch(directory) { raise Error, "#{path}: not in a `migrate` or `post_migrate` directory" }
        end

        def index_operations(source)
          CallWalker.new(source).calls
            .select { |call| INDEX_HELPERS.include?(call.name) }
            .map { |call| IndexOperation.new(source, call).to_h }
        end
      end
    end
  end
end
