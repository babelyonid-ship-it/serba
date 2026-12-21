# frozen_string_literal: true

module Mutations
  module ArtifactRegistry
    module Repositories
      # Name and format are immutable, so name is identity only and format is not
      # exposed. Only supplied fields are forwarded, leaving an omitted field
      # untouched rather than cleared.
      class Update < Base
        graphql_name 'ArtifactCentralRepositoryUpdate'
        description 'Updates a repository in Artifact Central. Artifact Central writes the ' \
          'metadata fields and the settings in one transaction, so a failed update applies none ' \
          'of the changes. Does not update the repository if the `artifact_registry_ui` feature flag ' \
          'is disabled, or if `rpmSettings` or `debianSettings` is supplied and the ' \
          '`artifact_registry_go_debian_rpm` feature flag is disabled or the repository has another format.'

        include ::ArtifactRegistry::AcceptsRemoteSettings
        include ::ArtifactRegistry::AcceptsUpstreamRepositoryIds
        include ::ArtifactRegistry::AcceptsRpmSettings
        include ::ArtifactRegistry::AcceptsDebianSettings

        validates mutually_exclusive: %i[settings rpm_settings debian_settings]

        # Artifact Registry performs the per-operation authorization check, and this
        # mutation owns no group or project to scope a token against.
        authorize_granular_token skip_reason: :external_service_authorizes

        argument :name, GraphQL::Types::String,
          required: true,
          description: 'Name of the repository to update, unique within the organization. Cannot be changed.'

        # A repository always has a visibility, so unlike description there is no
        # null that means "clear it".
        argument :visibility, ::Types::ArtifactRegistry::RepositoryVisibilityEnum,
          required: false,
          validates: { allow_null: false },
          description: 'Who can read the repository.'

        argument :description, GraphQL::Types::String,
          required: false,
          description: 'Human-readable description of the repository.'

        field :repository, ::Types::ArtifactRegistry::RepositoryType,
          null: true,
          # Artifact Registry authorized the update, and Base already checked this ability on the organization.
          # The skip also covers the settings, rpmSettings and debianSettings children, whose bare hashes have
          # no policy, so the type check on them would raise rather than deny.
          skip_type_authorization: [:read_artifact_central],
          description: 'Repository updated. Null when the update was not applied.'

        def resolve_artifact_registry(name:, **writable)
          ensure_artifact_registry_format_enabled!('rpm') if writable.key?(:rpm_settings)
          ensure_artifact_registry_format_enabled!('debian') if writable.key?(:debian_settings)

          changes = writable.slice(:visibility, :description, :settings, :rpm_settings, :debian_settings,
            :upstream_repository_ids)
          # Read before the write so the audit event can say what each value changed from, and so key settings
          # meet the repository's format. A failed read fails the mutation, as the update would. Not atomic,
          # so a concurrent edit can leave `from` behind.
          if audited_change?(changes) || key_settings?(changes)
            previous = artifact_registry_client.repository(slug: artifact_registry_slug, name: name)
          end

          # Artifact Registry decodes settings by the stored format, and both formats take the same key
          # fields, so it would apply one format's keys to the other's repository.
          mismatch = key_settings_format_mismatch(previous, changes)
          if mismatch
            errors << mismatch
            return
          end

          repository = artifact_registry_client.update_repository(
            slug: artifact_registry_slug,
            name: name,
            **changes
          )

          audit_repository_change('artifact_registry_repository_updated', repository_name: name) do
            # Never the settings input itself: it can hold upstream credentials.
            changed_fields = changes.keys.map(&:to_s)

            {
              message: "Updated Artifact Central repository #{name}: #{changed_fields.join(', ')}",
              additional_details: { repository_id: repository.id, changed_fields: changed_fields,
                                    visibility: repository.visibility }
                .merge(value_changes(previous, repository, changes))
            }
          end

          { repository: present_repository(repository) }
        end

        private

        # @note The upstream URL is the only settings value recorded. It is already readable through the
        #   API, and Artifact Registry refuses a URL carrying userinfo, a query or a fragment.
        def value_changes(previous, repository, changes)
          return {} unless previous

          from = audited_values(previous, changes)
          to = audited_values(repository, changes)
          # The edit form resends unchanged fields, so keep only the values that differ.
          changed = to.keys.reject { |key| from[key] == to[key] }
          return {} if changed.empty?

          # Nested: the audit API and log stringify top-level `from` and `to`.
          { changed_values: { from: from.slice(*changed), to: to.slice(*changed) } }
        end

        def audited_change?(changes)
          changes.key?(:visibility) || changes.key?(:description) || changes.fetch(:settings, {}).key?(:url)
        end

        def key_settings?(changes)
          changes.key?(:rpm_settings) || changes.key?(:debian_settings)
        end

        # @note A nil read falls through to the write, which answers a missing repository as before.
        def key_settings_format_mismatch(repository, changes)
          return unless repository

          if changes.key?(:rpm_settings) && !repository.rpm?
            s_('ArtifactRegistry|rpmSettings is only accepted for an RPM repository.')
          elsif changes.key?(:debian_settings) && !repository.debian?
            s_('ArtifactRegistry|debianSettings is only accepted for a Debian repository.')
          end
        end

        def audited_values(repository, changes)
          values = { visibility: repository.visibility, description: repository.description }.slice(*changes.keys)
          values[:upstream_url] = audited_url(repository.settings['url']) if changes.fetch(:settings, {}).key?(:url)
          values
        end

        # @note Defense in depth: a stored URL should never carry these parts, but they could hold secrets.
        def audited_url(url)
          url && Addressable::URI.parse(url).omit(:user, :password, :query, :fragment).to_s
        rescue Addressable::URI::InvalidURIError
          nil
        end
      end
    end
  end
end
