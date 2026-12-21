# frozen_string_literal: true

module DependencyManagement
  module SecurityUpdate
    # Parses the output.json artifact produced by the dependency management
    # orchestrator. Extracts only the fields needed to commit files and
    # create a merge request.
    #
    # See: https://gitlab.com/gitlab-org/security-products/dependency-management/orchestrator
    class OutputParser
      ParseError = Class.new(StandardError)

      DependencyChange = Struct.new(:name, :previous_version, :version, keyword_init: true)
      UpdatedFile = Struct.new(:path, :content, :encoding, :deleted, keyword_init: true)
      # A dependency the job asked for that the updater reports as not updated, with the stage and the reason.
      FailedDependency = Struct.new(:name, :directory, :stage, :reason, :kept_dependency, keyword_init: true)
      Result = Struct.new(:dependencies, :updated_files, :failed_dependencies, keyword_init: true) do
        def version_for(name)
          change_for(name)&.version
        end

        def change_for(name)
          wanted = OutputParser.comparable_name(name)
          dependencies.find { |dependency| OutputParser.comparable_name(dependency.name) == wanted }
        end

        def failure_for(name)
          wanted = OutputParser.comparable_name(name)
          failed_dependencies.find { |dependency| OutputParser.comparable_name(dependency.name) == wanted }
        end
      end

      # Updater and SBOM spellings of a package name can differ in case, so every name comparison goes through here.
      def self.comparable_name(name)
        name.to_s.downcase(:fold)
      end

      # @note With failed_overrides_updated, a name in both arrays counts as failed, as a batch needs.
      #   Single-dependency runs keep it.
      def self.parse(raw_json, failed_overrides_updated: false)
        # SafeParser raises NoMethodError on nil, and an empty string parses to nil, which fails the check below.
        data = Gitlab::Json::SafeParser.parse(raw_json.to_s)
        raise ParseError, 'output.json must be a JSON object' unless data.is_a?(Hash)
        # SafeParser decodes an unpaired surrogate escape such as \ud800 to bytes that are not UTF-8, without raising.
        raise ParseError, 'Invalid JSON in output.json: a string is not valid UTF-8' unless valid_utf8?(data)

        failed = parse_failed_dependencies(data)
        failed_names = failed_overrides_updated ? failed.to_set { |dep| comparable_name(dep.name) } : Set.new

        Result.new(
          # The updater lists a dependency in both arrays when its file update failed after its check.
          dependencies: parse_dependencies(data).reject { |dep| failed_names.include?(comparable_name(dep.name)) },
          updated_files: parse_updated_files(data),
          failed_dependencies: failed
        )
      rescue JSON::ParserError => e
        raise ParseError, "Invalid JSON in output.json: #{e.message}"
      end

      def self.parse_dependencies(data)
        Array(data['dependency_updates']).filter_map do |dep|
          next unless dep.is_a?(Hash) && dep['name'].present?

          DependencyChange.new(
            name: dep['name'].to_s,
            previous_version: dep['previous_version'].to_s,
            version: dep['new_version'].to_s
          )
        end
      end

      def self.parse_updated_files(data)
        Array(data['updated_files']).filter_map do |file|
          next unless file.is_a?(Hash) && file['directory'].present? && file['name'].present?

          path = sanitize_path(file['directory'], file['name'])
          next unless path

          UpdatedFile.new(
            path: path,
            content: file['content'].to_s,
            # The updater sends a binary file, such as Yarn Berry's install state, as base64.
            encoding: file['binary'] == true ? 'base64' : 'text',
            # The updater removes a vendored archive, such as an old `.yarn/cache` zip, when its version moves.
            deleted: file['deleted'] == true
          )
        end
      end

      def self.parse_failed_dependencies(data)
        Array(data['failed_dependencies']).filter_map do |entry|
          next unless entry.is_a?(Hash) && entry['name'].present?

          # conflicts_with names the dependency the updater kept when its retry dropped this one.
          kept_dependency = entry['conflicts_with']
          # PostgreSQL rejects a NUL in text, so a name holding one would fail the description's save.
          kept_dependency = nil unless kept_dependency.is_a?(String) &&
            kept_dependency.length <= ::Sbom::Component::NAME_MAX_LENGTH && kept_dependency.exclude?("\0")

          FailedDependency.new(
            name: entry['name'].to_s,
            directory: entry['directory'].to_s,
            stage: entry['stage'].to_s,
            reason: entry['reason'].to_s,
            kept_dependency: kept_dependency.presence
          )
        end
      end

      def self.sanitize_path(directory, name)
        # Reject name values that are absolute paths (e.g. "/etc/passwd")
        # to prevent Pathname#join from discarding the directory entirely.
        return if name.start_with?('/')

        # The directory from the dependency updater always starts with a leading "/"
        # (e.g. "/" or "/src"), indicating the project root.
        # Strip the leading "/" so Pathname doesn't interpret it as an absolute filesystem path.
        relative_dir = directory.delete_prefix('/')
        normalized = Pathname.new(relative_dir).join(name).cleanpath.to_s

        return if normalized.start_with?('/', '..')

        normalized
      end

      def self.valid_utf8?(value)
        case value
        when String then value.valid_encoding?
        when Array then value.all? { |item| valid_utf8?(item) }
        when Hash then value.all? { |key, item| valid_utf8?(key) && valid_utf8?(item) }
        else true
        end
      end

      private_class_method :parse_dependencies, :parse_updated_files, :parse_failed_dependencies, :sanitize_path,
        :valid_utf8?
    end
  end
end
