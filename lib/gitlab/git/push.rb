# frozen_string_literal: true

module Gitlab
  module Git
    class Push
      include Gitlab::Utils::StrongMemoize

      attr_reader :ref, :oldrev, :newrev

      def initialize(project, oldrev, newrev, ref)
        @project = project
        @oldrev = oldrev.presence || Gitlab::Git::SHA1_BLANK_SHA
        @newrev = newrev.presence || Gitlab::Git::SHA1_BLANK_SHA
        @ref = ref
      end

      def branch_name
        Gitlab::Git.branch_name(@ref)
      end
      strong_memoize_attr :branch_name

      def branch_added?
        Gitlab::Git.blank_ref?(@oldrev)
      end

      def branch_removed?
        Gitlab::Git.blank_ref?(@newrev)
      end

      def branch_updated?
        branch_push? && !branch_added? && !branch_removed?
      end

      def force_push?
        Gitlab::Checks::ForcePush.force_push?(@project, @oldrev, @newrev)
      end
      strong_memoize_attr :force_push?

      def branch_push?
        Gitlab::Git.branch_ref?(@ref)
      end
      strong_memoize_attr :branch_push?

      def modified_paths
        raise ArgumentError, 'Unable to calculate modified paths!' unless branch_updated?

        @project.repository.diff_stats(@oldrev, @newrev).paths
      end
      strong_memoize_attr :modified_paths

      def changed_paths
        raise ArgumentError, 'No path changes to compute' unless branch_updated?

        commits = [Gitlab::Git::DiffTree.new(@oldrev, @newrev)]
        @project.repository.find_changed_paths(commits, merge_commit_diff_mode: :all_parents)
      end
      strong_memoize_attr :changed_paths
    end
  end
end
