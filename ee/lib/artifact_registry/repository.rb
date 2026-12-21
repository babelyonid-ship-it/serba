# frozen_string_literal: true

module ArtifactRegistry
  class Repository < ValueObject
    include TimeCoercion

    KIND_HOSTED = 'hosted'
    KIND_REMOTE = 'remote'
    KIND_VIRTUAL = 'virtual'

    attr_reader :permissions

    expose_attribute :id, :name, :format, :kind, :visibility, :description,
      :artifacts_count, :downloads_count, :size_bytes, :created_by, :updated_by

    def initialize(attributes = {}, permissions = nil)
      super(attributes)
      @permissions = permissions
    end

    def packages?
      Formats::PACKAGE_FORMATS.include?(format)
    end

    def images?
      Formats::IMAGE_FORMATS.include?(format)
    end

    # `packages` or `images`; nil for a format GitLab does not know.
    def collection
      Formats::REGISTRY[format]&.collection
    end

    # @return [Boolean] whether the format's versions carry file rows; Debian, RPM, and Go versions have none
    def files?
      Formats::FILE_FORMATS.include?(format)
    end

    # @return [Boolean] whether Artifact Registry serves version statistics for the format; Go does, without file rows
    def version_statistics?
      Formats::VERSION_STATISTICS_FORMATS.include?(format)
    end

    def npm?
      format == 'npm'
    end

    def rpm?
      format == 'rpm'
    end

    def debian?
      format == 'debian'
    end

    def hosted?
      kind == KIND_HOSTED
    end

    def remote?
      kind == KIND_REMOTE
    end

    def virtual?
      kind == KIND_VIRTUAL
    end

    # @note A virtual repository, or one whose format GitLab does not know, takes none, because its lists
    #   resolve null.
    def artifact_filters
      return [] if virtual? || Formats::ARTIFACT_FORMATS.exclude?(format)

      Formats.artifact_filters(format)
    end

    def created_at
      parse_time(@attributes['created_at'])
    end

    def last_updated_at
      parse_time(@attributes['last_updated_at'])
    end

    def settings
      settings = @attributes['settings']

      settings.is_a?(Hash) ? settings : {}
    end
  end
end
