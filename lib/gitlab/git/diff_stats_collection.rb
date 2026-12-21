# frozen_string_literal: true

module Gitlab
  module Git
    class DiffStatsCollection
      include Gitlab::Utils::StrongMemoize
      include Enumerable

      def initialize(diff_stats)
        @collection = diff_stats
      end

      def each(&block)
        @collection.each(&block)
      end

      def find_by_path(path)
        indexed_by_path[path]
      end

      def paths
        @collection.map(&:path)
      end

      def real_size(max_files: ::Commit.diff_max_files)
        if paths.size > max_files
          "#{max_files}+"
        else
          paths.size.to_s
        end
      end

      private

      def indexed_by_path
        index_by(&:path)
      end
      strong_memoize_attr :indexed_by_path
    end
  end
end
