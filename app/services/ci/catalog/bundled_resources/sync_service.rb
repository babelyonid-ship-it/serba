# frozen_string_literal: true

module Ci
  module Catalog
    module BundledResources
      # Syncs this cell's bundled components with the list served by the cell that
      # collects them. On that cell every listed version already matches, so a run
      # fetches nothing. A version is written only once every one of its components
      # has been fetched and verified, because a customer cell has no source project
      # to fall back to.
      class SyncService
        include Gitlab::Utils::StrongMemoize

        VersionKey = ::Gitlab::Ci::Catalog::Bundle::VersionKey

        def initialize(client: ::Gitlab::Ci::Catalog::Bundle::SyncClient.new)
          @client = client
          @rate_limited = false
          @stats = { versions_synced: 0, versions_deferred: 0, versions_failed: 0 }
        end

        def execute
          return ServiceResponse.success(message: 'Cells are not enabled') unless ::Gitlab.config.cell.enabled

          listed_versions = fetch_listed_versions
          return error('Could not list bundled components', :list_failed) unless listed_versions

          sync_listed_versions(listed_versions)

          ServiceResponse.success(payload: stats)
        end

        private

        attr_reader :client, :stats

        # @note Returns nil when the list could not be fetched in full.
        def fetch_listed_versions
          client.list_components.each_with_object({}) do |entry, versions|
            key = VersionKey.new(entry['server_fqdn'].downcase, entry['full_path'].downcase, entry['semver'])
            (versions[key] ||= {})[entry['name']] = entry['file_sha256']
          end
        rescue ::Gitlab::Ci::Catalog::Bundle::SyncClient::RequestError => e
          log_failure('Could not list bundled components', e)

          nil
        end

        def sync_listed_versions(listed_versions)
          listed_versions.each do |key, listed_digests|
            local_version = local_versions[key]
            local_digests = local_version ? local_digests_for(local_version) : {}
            names_to_fetch = listed_digests.keys.reject { |name| listed_digests[name] == local_digests[name] }
            next if names_to_fetch.empty?

            if @rate_limited
              stats[:versions_deferred] += 1
              next
            end

            sync_version(key, local_version, listed_digests, names_to_fetch)
          end
        end

        def sync_version(key, local_version, listed_digests, names_to_fetch)
          metadata = fetch_version_metadata(key) unless local_version
          components = names_to_fetch.map { |name| fetch_component(key, name, listed_digests[name]) }

          StoreSyncedVersionService.new(
            key,
            components: components,
            version: local_version,
            metadata: metadata
          ).execute

          stats[:versions_synced] += 1
        rescue ::Gitlab::Ci::Catalog::Bundle::SyncClient::RateLimitedError => e
          @rate_limited = true
          stats[:versions_deferred] += 1
          log_failure('Bundled component fetches are rate limited', e, key)
        rescue ::Gitlab::Ci::Catalog::Bundle::SyncClient::RequestError, ActiveRecord::ActiveRecordError => e
          stats[:versions_failed] += 1
          log_failure('Could not sync bundled version', e, key)
        rescue StandardError => e
          stats[:versions_failed] += 1
          ::Gitlab::ErrorTracking.track_exception(
            e, server_fqdn: key.server_fqdn, full_path: key.full_path, semver: key.semver
          )
        end

        def fetch_version_metadata(key)
          client.fetch_version(server_fqdn: key.server_fqdn, full_path: key.full_path, semver: key.semver)
        end

        def fetch_component(key, name, listed_digest)
          fetched = client.fetch_component(
            server_fqdn: key.server_fqdn, full_path: key.full_path, semver: key.semver, name: name
          )
          content = fetched['content'].to_s

          unless ActiveSupport::SecurityUtils.secure_compare(Digest::SHA256.hexdigest(content), listed_digest.to_s)
            raise ::Gitlab::Ci::Catalog::Bundle::SyncClient::RequestError, "Digest of component #{name} does not match"
          end

          { name: name, spec: fetched['spec'] || {}, content: content }
        end

        def local_versions
          ::Ci::Catalog::BundledResources::Version
            .preload_bundled_resource_and_components
            .to_h do |version|
              resource = version.bundled_resource

              [VersionKey.new(resource.server_fqdn, resource.full_path, version.semver.to_s), version]
            end
        end
        strong_memoize_attr :local_versions

        def local_digests_for(version)
          version.components.to_h do |component|
            [component.name, component.file_sha256 && Base64.decode64(component.file_sha256).unpack1('H*')]
          end
        end

        def error(message, reason)
          ServiceResponse.error(message: message, reason: reason)
        end

        def log_failure(message, error, key = nil)
          log(
            Labkit::Fields::LOG_MESSAGE => message,
            Labkit::Fields::ERROR_TYPE => error.class.name,
            Labkit::Fields::ERROR_MESSAGE => error.message,
            :server_fqdn => key&.server_fqdn,
            Labkit::Fields::GL_PROJECT_PATH => key&.full_path,
            :semver => key&.semver
          )
        end

        def log(payload)
          ::Gitlab::AppJsonLogger.warn(payload.merge(Labkit::Fields::CLASS_NAME => self.class.name))
        end
      end
    end
  end
end
