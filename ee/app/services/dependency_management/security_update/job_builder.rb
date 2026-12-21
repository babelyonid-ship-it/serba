# frozen_string_literal: true

module DependencyManagement
  module SecurityUpdate
    class JobBuilder
      include Gitlab::Utils::StrongMemoize
      include Gitlab::Loggable

      # Builds a job configuration hash compatible with the dependency-management orchestrator, which substitutes the
      # `${VARIABLE}` placeholders in registry credentials. Dismissed versions are [name, closed version] pairs.
      # See: https://gitlab.com/gitlab-org/security-products/dependency-management/orchestrator/-/blob/main/schema.json

      # Maps GitLab package manager names to orchestrator ecosystem names.
      PACKAGE_MANAGER_MAPPING = {
        'bundler' => 'bundler',
        'maven' => 'maven',
        'gradle' => 'gradle',
        'pip' => 'python',
        'pipenv' => 'python',
        'poetry' => 'python',
        'setuptools' => 'python',
        'uv' => 'uv',
        'npm' => 'npm_and_yarn',
        'yarn' => 'npm_and_yarn',
        'pnpm' => 'npm_and_yarn',
        'bun' => 'bun',
        'go' => 'go_modules',
        'cargo' => 'cargo',
        'nuget' => 'nuget',
        'pub' => 'pub',
        'swift' => 'swift'
      }.freeze

      # Ecosystems whose components GitLab stores as "group/artifact" but the
      # updater identifies as "group:artifact".
      COLON_SEPARATED_ECOSYSTEMS = %w[maven gradle].freeze

      # The orchestrator no longer defaults to blocking major version bumps (see
      # https://gitlab.com/gitlab-org/security-products/dependency-management/updater/-/merge_requests/160),
      # so the job builder sends explicit ignore-conditions derived from the
      # configured upgrade policy: the highest version bump the update may contain.
      IGNORED_UPDATE_TYPES_BY_UPGRADE_POLICY = {
        'patch' => %w[version-update:semver-minor version-update:semver-major],
        'minor' => %w[version-update:semver-major],
        'major' => []
      }.freeze

      # No end-to-end run yet shows that Dependabot accepts the converted ranges for these.
      ECOSYSTEMS_WITHOUT_ADVISORIES = %w[gradle nuget pub swift].freeze

      AdvisoryPackage = Struct.new(:purl_type, :name, :dependency_name, keyword_init: true)
      private_constant :ECOSYSTEMS_WITHOUT_ADVISORIES, :AdvisoryPackage

      # GitLab stores the component as "namespace/name" (see Sbom::Occurrence), but the
      # updater identifies Maven/Gradle dependencies as "group:artifact". Convert the
      # namespace/name boundary (the last slash) so the updater matches the dependency.
      def self.updater_dependency_name(ecosystem, component_name)
        return component_name unless COLON_SEPARATED_ECOSYSTEMS.include?(ecosystem)

        namespace, separator, name = component_name.rpartition('/')
        separator.empty? ? component_name : "#{namespace}:#{name}"
      end

      def initialize(request:, project:, auto_remediation_configuration: {}, credentials: [], dismissed_versions: [])
        @request = request
        @project = project
        @auto_remediation_configuration = auto_remediation_configuration
        @credentials = credentials
        @dismissed_versions = dismissed_versions
      end

      def build
        {
          'package-manager' => package_manager,
          'source' => source_config,
          'dependencies' => updater_dependency_names,
          'cooldown' => cooldown_config,
          'ignore-conditions' => ignore_conditions,
          'credentials' => credentials.presence,
          'security-advisories' => security_advisories
        }.compact
      end

      def to_json(*_args)
        build.to_json
      end

      private

      attr_reader :request, :project, :auto_remediation_configuration, :credentials, :dismissed_versions

      def package_manager
        PACKAGE_MANAGER_MAPPING.fetch(request.ecosystem, request.ecosystem)
      end

      def updater_dependency_names
        request.dependency_names.map { |name| self.class.updater_dependency_name(request.ecosystem, name) }
      end

      def source_config
        {
          'repo' => project.full_path,
          'directories' => [directory_from_filepath]
        }
      end

      def directory_from_filepath
        return '/' if request.filepath.blank?

        dir = File.dirname(request.filepath)
        dir == '.' ? '/' : "/#{dir}"
      end

      def cooldown_config
        days = auto_remediation_configuration[:cooldown]
        return unless days

        { 'default-days' => days }
      end

      def ignore_conditions
        update_types = IGNORED_UPDATE_TYPES_BY_UPGRADE_POLICY.fetch(auto_remediation_configuration[:upgrade_policy], [])
        conditions = []
        conditions << { 'dependency-name' => '*', 'update-types' => update_types } if update_types.any?
        conditions.concat(dismissal_conditions)
        conditions.presence
      end

      # @note The updater takes the newest allowed version for a dependency without advisories, so every version up to
      #   the closed one is ignored and it comes back only with a newer release. Advisories can need a fix below it.
      def dismissal_conditions
        advised_names = Array(security_advisories).to_set { |entry| entry['dependency-name'] }

        dismissed_versions.map do |name, version|
          dependency_name = self.class.updater_dependency_name(request.ecosystem, name)
          operator = advised_names.include?(dependency_name) ? '=' : '<='

          { 'dependency-name' => dependency_name, 'version-requirement' => "#{operator} #{version}" }
        end
      end

      # @note Every advisory for the package, not only those covering the installed version, so the
      #   version the updater proposes is outside all of them. An advisory whose finding is dismissed is
      #   still sent, because the dismissal does not make a version inside it safe.
      def security_advisories
        return unless Feature.enabled?(:dependency_management_security_advisories, project)
        return if ECOSYSTEMS_WITHOUT_ADVISORIES.include?(request.ecosystem)

        rows_by_package = ::PackageMetadata::API.each_affected_package_batch(advisory_packages).flat_map(&:itself) # rubocop:disable Gitlab/PackageMetadataBoundary -- Reviewed PMDB reader, through PackageMetadata::API
          .group_by { |row| [row.purl_type, row.package_name] }

        advisory_packages.flat_map do |package|
          rows = rows_by_package.fetch([package.purl_type, package.name], [])

          AdvisoryConverter.entries(rows, dependency_name: package.dependency_name) do |unsendable|
            log_unsent_advisories(package, unsendable)
          end
        end.presence
      rescue *::PackageMetadata::API::TRANSIENT_DATABASE_ERRORS => e # rubocop:disable Gitlab/PackageMetadataBoundary -- Reviewed PMDB reader, through PackageMetadata::API
        # Without advisories the job is a plain update, as with the flag off, instead of failing the scheduler run.
        Gitlab::ErrorTracking.track_exception(e, project_id: project.id)
        nil
      end
      strong_memoize_attr :security_advisories

      # @note Ingestion stores advisory package names normalised, such as "pyyaml" for "PyYAML".
      def advisory_packages
        singles = request.requests.uniq(&:dependency)
        ActiveRecord::Associations::Preloader
          .new(records: singles.map(&:sbom_occurrence), associations: :component).call

        singles.map do |single|
          purl_type = single.sbom_occurrence.purl_type.to_s

          AdvisoryPackage.new(
            purl_type: purl_type,
            name: ::Sbom::PackageUrl::Normalizer.normalize_name(type: purl_type, text: single.dependency.to_s),
            dependency_name: self.class.updater_dependency_name(request.ecosystem, single.dependency)
          )
        end
      end
      strong_memoize_attr :advisory_packages

      def log_unsent_advisories(package, rows)
        Gitlab::AppLogger.warn(build_structured_payload_labkit(
          message: 'DependencyManagement: sending no advisories for a package with a range that cannot be sent',
          Labkit::Fields::GL_PROJECT_ID => project.id,
          purl_type: package.purl_type,
          package_name: package.name,
          unsent_advisories: rows.map do |row|
            { advisory_xid: row.advisory.advisory_xid, affected_range: row.affected_range }
          end
        ))
      end
    end
  end
end
