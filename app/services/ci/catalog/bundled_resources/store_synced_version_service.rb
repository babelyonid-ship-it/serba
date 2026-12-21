# frozen_string_literal: true

module Ci
  module Catalog
    module BundledResources
      # Stores one bundled version that a cell synced. Uploads every component before any
      # row is written, like CollectAndStoreService. The object key comes from the natural
      # key, so a retry overwrites the same object.
      class StoreSyncedVersionService
        # @note `metadata` comes from the version API and is needed only when the cell has no local `version`.
        def initialize(key, components:, version: nil, metadata: nil)
          @key = key
          @components = components
          @version = version
          @metadata = metadata
        end

        def execute
          # Validating all of them first keeps a version's stored objects untouched when one is invalid.
          built = components.map { |fetched| [build_component(fetched), fetched[:content]] }
          built.map(&:first).each(&:validate!)
          documents = built.map { |component, content| upload(component, content) }
          bundled_version = ::Ci::Catalog::BundledResource.transaction { persist(documents) }

          ServiceResponse.success(payload: { version: bundled_version })
        end

        private

        attr_reader :key, :components, :version, :metadata

        delegate :server_fqdn, :full_path, :semver, to: :key

        def persist(documents)
          bundled_version = version || create_version

          upsert_components(documents, bundled_version)
          bundled_version.bundled_resource.refresh_latest_released_at!

          bundled_version
        end

        # @note The record is unsaved, and carries only what ObjectKey reads off the records.
        def build_component(fetched)
          component = ::Ci::Catalog::BundledResources::Component.new(
            name: fetched[:name],
            spec: fetched[:spec],
            bundled_resource: ::Ci::Catalog::BundledResource.new(server_fqdn: server_fqdn, full_path: full_path),
            version: ::Ci::Catalog::BundledResources::Version.new(semver: semver)
          )
          component.file = ::CarrierWaveStringFile.new_file(
            file_content: fetched[:content], filename: component.name, content_type: 'application/json'
          )
          component
        end

        def upload(component, content)
          component.store_file!
          component.write_file_identifier

          {
            name: component.name,
            spec: component.spec,
            file: component[:file],
            file_store: component.file.object_store,
            file_sha256: Base64.strict_encode64(Digest::SHA256.digest(content))
          }
        end

        def create_version
          bundled_resource = upsert_and_find(
            ::Ci::Catalog::BundledResource,
            {
              server_fqdn: server_fqdn,
              full_path: full_path,
              name: metadata['name'],
              description: metadata['description'],
              latest_released_at: metadata['released_at']
            },
            unique_by: [:server_fqdn, :full_path],
            on_duplicate: Arel.sql(<<~SQL.squish)
              name = excluded.name,
              description = excluded.description,
              updated_at = excluded.updated_at
            SQL
          )
          bundled_version = upsert_and_find(
            ::Ci::Catalog::BundledResources::Version,
            {
              catalog_bundled_resource_id: bundled_resource.id,
              released_at: metadata['released_at'],
              **semver_attributes
            },
            unique_by: %i[catalog_bundled_resource_id semver_major semver_minor semver_patch semver_prerelease]
          )

          bundled_version.update!(readme: metadata['readme'])
          bundled_version
        end

        def upsert_components(documents, bundled_version)
          now = Time.current
          rows = documents.map do |document|
            document.merge(
              catalog_bundled_resource_id: bundled_version.catalog_bundled_resource_id,
              catalog_bundled_version_id: bundled_version.id,
              created_at: now
            )
          end

          ::Ci::Catalog::BundledResources::Component.upsert_all(
            rows,
            unique_by: %i[catalog_bundled_version_id name],
            update_only: %i[spec file file_store file_sha256]
          )
        end

        # @note `semver_prefixed` is copied because ObjectKey's path uses semver.to_s,
        #   which re-adds the `v` only when prefixed.
        def semver_attributes
          ::Ci::Catalog::BundledResources::Version.new(semver: semver)
            .slice(:semver_major, :semver_minor, :semver_patch, :semver_prerelease, :semver_prefixed)
            .symbolize_keys
        end

        def upsert_and_find(model, attributes, unique_by:, **options)
          id = model.upsert(attributes, unique_by: unique_by, returning: %w[id], **options).rows.flatten.first

          model.find(id)
        end
      end
    end
  end
end
