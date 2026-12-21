# frozen_string_literal: true

module Gitlab
  module Ci
    module Parsers
      module Coverage
        class JacocoPathResolver
          include Gitlab::Utils::StrongMemoize

          def initialize(merge_request_file_paths, worktree_paths:)
            @merge_request_file_paths = merge_request_file_paths
            @worktree_paths = worktree_paths
          end

          def resolve(package_name:, sourcefile_name:, group_names: [])
            return if sourcefile_name.blank?

            relative_path = [package_name, sourcefile_name].reject(&:blank?).join('/')
            basename = File.basename(sourcefile_name)
            mr_paths = merge_request_paths_by_basename[basename]
            return unless mr_paths

            mr_candidates = matching_candidates(mr_paths, relative_path)
            return if mr_candidates.empty?

            active_groups = group_names.reject(&:blank?)
            return mr_candidates.first if active_groups.empty?

            resolve_group_match(mr_candidates, relative_path, active_groups, basename)
          end

          private

          attr_reader :merge_request_file_paths, :worktree_paths

          def resolve_group_match(mr_candidates, relative_path, active_groups, basename)
            group_segments = active_groups.flat_map { |group| group.split('/') }.reject(&:blank?)

            root_match = match_root(with_prefix_segments(mr_candidates, relative_path), group_segments)
            return root_match if root_match

            all_candidates = combined_candidates(mr_candidates, relative_path, basename)
            candidates_with_prefix = with_prefix_segments(all_candidates, relative_path)
            innermost_segments = active_groups.last.split('/').reject(&:blank?)
            segment_tiers = [group_segments, innermost_segments].reject(&:empty?).uniq

            matched = segment_tiers.lazy.filter_map do |segments|
              match_root(candidates_with_prefix, segments) || match_ordered(candidates_with_prefix, segments)
            end.first

            unless matched
              return if all_candidates.size > mr_candidates.size

              return mr_candidates.first
            end

            matched if mr_candidates.include?(matched)
          end

          def combined_candidates(mr_candidates, relative_path, basename)
            return mr_candidates if worktree_paths.blank?

            repo_paths = worktree_paths_by_basename[basename]
            return mr_candidates unless repo_paths

            suffix = "/#{relative_path}"
            mr_candidates | repo_paths.select { |path| path == relative_path || path.end_with?(suffix) }
          end

          def matching_candidates(paths, relative_path)
            suffix = "/#{relative_path}"
            paths.select { |full_path| full_path == relative_path || full_path.end_with?(suffix) }
          end

          def with_prefix_segments(candidates, relative_path)
            suffix = "/#{relative_path}"
            candidates.map do |path|
              segments = path == relative_path ? [] : path.delete_suffix(suffix).split('/')
              [path, segments]
            end
          end

          def match_root(candidates_with_prefix, segments)
            match = candidates_with_prefix.find do |_path, prefix_segments|
              prefix_segments.first(segments.length) == segments
            end

            match&.first
          end

          # @note Matches across all prefix segments, including source roots such as `src/main/java`.
          def match_ordered(candidates_with_prefix, segments)
            match = candidates_with_prefix.find do |_path, prefix_segments|
              needle_index = 0
              prefix_segments.any? do |segment|
                next false unless segment == segments[needle_index]

                needle_index += 1
                needle_index == segments.length
              end
            end

            match&.first
          end

          def merge_request_paths_by_basename
            merge_request_file_paths.group_by { |path| File.basename(path) }
          end
          strong_memoize_attr :merge_request_paths_by_basename

          def worktree_paths_by_basename
            mr_basenames = merge_request_paths_by_basename
            index = {}

            worktree_paths.each do |path|
              basename = File.basename(path)
              next unless mr_basenames.key?(basename)

              (index[basename] ||= []) << path
            end

            index
          end
          strong_memoize_attr :worktree_paths_by_basename
        end
      end
    end
  end
end
