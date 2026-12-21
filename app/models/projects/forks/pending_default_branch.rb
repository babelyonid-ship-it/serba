# frozen_string_literal: true

module Projects
  module Forks
    # RepositoryForkWorker creates the fork repository asynchronously,
    # so report the branch the fork will end up with until then.
    class PendingDefaultBranch
      IN_PROGRESS_STATUSES = %w[scheduled started].freeze
      private_constant :IN_PROGRESS_STATUSES

      def initialize(project)
        @project = project
      end

      def branch_name
        return unless project.empty_repo?
        return unless IN_PROGRESS_STATUSES.include?(project.import_status)

        fork_data = project.import_data&.data
        return unless fork_data&.key?(ProjectImportData::FORK_BRANCH_KEY)

        fork_data[ProjectImportData::FORK_BRANCH_KEY].presence || source_default_branch
      end

      private

      attr_reader :project

      def source_default_branch
        source = project.forked_from_project
        source.default_branch if source && !source.empty_repo?
      end
    end
  end
end
