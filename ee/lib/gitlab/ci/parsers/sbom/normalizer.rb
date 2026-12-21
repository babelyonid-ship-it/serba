# frozen_string_literal: true

module Gitlab
  module Ci
    module Parsers
      module Sbom
        # Reads the components of a CycloneDX SBOM that no GitLab analyzer wrote, after the SBOM has passed
        # schema validation, and returns one entry for each package at each source file that declares it, or at the
        # default location when the SBOM records no file for the package. An entry holds the data of the component, the
        # source file it is listed at and the package manager that the SBOM records for it. An operating system
        # package, such as a `deb` package of an image, is installed and not declared by a source file, so it gets one
        # entry with no file and no package manager. A component typed `framework` is read as a library. A path longer
        # than the stored limit is read as no path. One class for each generator format reads what that generator
        # records, and the normalizer asks every format the same questions (see Format).
        class Normalizer
          DEFAULT_PATH = '3rd Party Input File Path Unknown'
          FRAMEWORK_TYPE = 'framework'
          LIBRARY_TYPE = 'library'

          # The longest path that an occurrence stores. The occurrence validates its path with this limit.
          MAX_PATH_LENGTH = 1024

          Entry = Struct.new(:data, :path, :recorded_package_manager)

          # @note The default path names no file in the repository, so a location at it has no file to link to.
          # @param path [String, nil]
          # @return [Boolean]
          def self.default_path?(path)
            path == DEFAULT_PATH
          end

          def initialize(data)
            @data = data
            @formats = [Syft.new, Cdxgen.new, Trivy.new(data)].freeze
          end

          def entries
            overlong_path_package_count = 0

            component_entries = components.flat_map do |component_data|
              entries, overlong_path = entries_of(component_data)
              overlong_path_package_count += 1 if overlong_path

              entries
            end

            log_overlong_paths(overlong_path_package_count)

            component_entries
          end

          private

          attr_reader :data, :formats

          # @note It returns the entries of the component, and whether a format that was asked records a path for it
          #   longer than MAX_PATH_LENGTH. An operating system package asks no format.
          def entries_of(component_data)
            component = library_typed(component_data)
            return [[Entry.new(component, nil, nil)], false] if operating_system_package?(component)

            recorded = recorded_package_manager(component)
            files, overlong_path = source_files(component)

            [files.map { |path| Entry.new(component, path, recorded) }, overlong_path]
          end

          # Some generators, such as cdxgen, type an ordinary library `framework`, and ingestion keeps only the
          # components typed `library`. The package URL checks of ingestion then decide what is ingested.
          def library_typed(component_data)
            return component_data unless component_data['type'] == FRAMEWORK_TYPE

            component_data.merge('type' => LIBRARY_TYPE)
          end

          # @note A format that records only paths longer than MAX_PATH_LENGTH, which cannot be stored, records no path,
          #   as for a blank path, and the normalizer asks the next format. It returns the paths of the first format
          #   that records one, or the default path, and whether a format that was asked records a path longer than
          #   MAX_PATH_LENGTH.
          def source_files(component_data)
            overlong_path = false

            files = first_recorded do |format|
              overlong_path ||= format.overlong_path?(component_data)
              format.source_files(component_data)
            end

            [files || [DEFAULT_PATH], overlong_path]
          end

          # @note One line for the report counts the packages for which a format that was asked records a path longer
          #   than MAX_PATH_LENGTH, to measure how often a path is too long.
          def log_overlong_paths(package_count)
            return if package_count == 0

            Gitlab::AppJsonLogger.info(
              message: 'Read a path of a third-party SBOM longer than the stored limit as no path',
              overlong_path_package_count: package_count,
              max_path_length: MAX_PATH_LENGTH
            )
          end

          def recorded_package_manager(component_data)
            first_recorded { |format| format.package_manager(component_data) }
          end

          # Returns the first answer that a format records, in the order of the formats, or nil when no format
          # records one. A format records an answer when the block returns a present value for it.
          def first_recorded
            formats.each do |format|
              answer = yield(format)
              return answer if answer.present?
            end

            nil
          end

          # A package URL that cannot be parsed is not read as an operating system package. The parser then skips
          # the component and logs the reason.
          def operating_system_package?(component_data)
            return false unless component_data['purl']

            purl_type = ::Sbom::PackageUrl.parse(component_data['purl']).type

            ::Enums::Sbom.container_scanning_purl_type?(purl_type)
          rescue ::Sbom::PackageUrl::InvalidPackageUrl
            false
          end

          def components
            data['components'] || []
          end
        end
      end
    end
  end
end
