# frozen_string_literal: true

module Gitlab
  module Ci
    module Parsers
      module Sbom
        class Normalizer
          # The questions that the normalizer asks every format about a component, each with the answer of a format
          # whose generator records nothing for it. A format overrides the questions that its generator records an
          # answer for, so the normalizer asks every format in the same way.
          class Format
            # @note A path longer than MAX_PATH_LENGTH cannot be stored, so a format that records one records no path,
            #   as for a blank path, and the normalizer then asks the next format.
            def source_files(component_data)
              recorded_paths(component_data).reject { |path| overlong?(path) }
            end

            def overlong_path?(component_data)
              recorded_paths(component_data).any? { |path| overlong?(path) }
            end

            # @note A generator that records none gets nil, and the normalizer then asks the next format.
            def package_manager(_component_data)
              nil
            end

            private

            # @note A generator that records none gets no path.
            def recorded_paths(_component_data)
              []
            end

            def overlong?(path)
              path.length > MAX_PATH_LENGTH
            end

            # @note The GitLab DS analyzer writes relative paths, without a leading slash.
            def relative_paths(paths)
              paths.map { |path| path.delete_prefix('/') }.compact_blank.uniq
            end
          end
        end
      end
    end
  end
end
