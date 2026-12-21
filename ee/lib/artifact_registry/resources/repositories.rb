# frozen_string_literal: true

module ArtifactRegistry
  module Resources
    class Repositories < Base
      # @note No 501 rescue, unlike {ArtifactRegistry::Client#version_statistics}: this route shipped with its handler.
      def repository_statistics(slug:, repository_name:, format:)
        guard_format!(format, Formats::ARTIFACT_FORMATS)
        guard_segments!(slug: slug, repository_name: repository_name)

        path = repository_statistics_path(slug, repository_name)
        count_key = "#{Formats.collection(format)}_count"

        nil_on_missing do
          response = user_request(:get, path, slug: slug)
          attributes = success_body(response, expected: Hash, slug: slug)

          raise_unexpected_success(response, slug: slug) if missing_expected_keys?(attributes, count_key)

          RepositoryStatistics.new(attributes)
        end
      end

      # @note No format check: the repository's format is not known here, so the caller checks it.
      def update_repository(
        slug:, name:, visibility: NOT_PROVIDED, description: NOT_PROVIDED, settings: NOT_PROVIDED,
        rpm_settings: NOT_PROVIDED, debian_settings: NOT_PROVIDED, upstream_repository_ids: NOT_PROVIDED
      )
        guard_segments!(slug: slug, name: name)
        raise ArgumentError, 'settings must not be nil' if settings.nil?
        raise ArgumentError, 'rpm_settings must not be nil' if rpm_settings.nil?
        raise ArgumentError, 'debian_settings must not be nil' if debian_settings.nil?
        raise ArgumentError, 'upstream_repository_ids must not be nil' if upstream_repository_ids.nil?

        provided_settings = provided_fields(settings: settings, rpm_settings: rpm_settings,
          debian_settings: debian_settings)

        if provided_settings.size > 1
          raise ArgumentError, 'settings, rpm_settings and debian_settings are mutually exclusive'
        end

        body = provided_fields(visibility: visibility, description: description,
          settings: provided_settings.values.fetch(0, NOT_PROVIDED), upstream_repository_ids: upstream_repository_ids)
        raise ArgumentError, 'at least one mutable field is required' if body.empty?

        response = user_request(:patch, repository_path(slug, name), slug: slug, body: body)

        Repository.new(success_body(response, expected: Hash, slug: slug))
      end

      def delete_repository(slug:, name:)
        guard_segments!(slug: slug, name: name)

        response = user_request(:delete, repository_path(slug, name), slug: slug, query: { destructive: true })

        raise_unexpected_success(response, slug: slug) unless [202, 204].include?(response.status)

        true
      rescue ApiError => e
        # False, not an error: the delete is idempotent, but callers that audit need to know nothing changed.
        return false if e.status == 404 && e.code == 'not_found'

        log_error(e, method: :delete, code: e.code, slug: slug) if e.status == 400

        raise
      end
    end
  end
end
