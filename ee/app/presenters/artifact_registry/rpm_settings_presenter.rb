# frozen_string_literal: true

module ArtifactRegistry
  # Pairs the settings of a hosted RPM repository with the organization it was read through, so the
  # signing keys can be read by id. Not a delegated presenter: that answers `is_a?(Hash)`, and
  # GraphQL then resolves every field as a hash key, skipping the readers below.
  class RpmSettingsPresenter
    attr_reader :organization

    def initialize(settings, organization:)
      @settings = settings
      @organization = organization
    end

    def signing_key_id
      settings['signing_key_id']
    end

    def signing_key_fingerprint
      settings['signing_key_fingerprint']
    end

    def secondary_signing_key_id
      settings['secondary_signing_key_id']
    end

    def secondary_signing_key_fingerprint
      settings['secondary_signing_key_fingerprint']
    end

    # @note A bare object has no policy class, so `DeclarativePolicy.class_for` would raise.
    def declarative_policy_subject
      organization
    end

    private

    attr_reader :settings
  end
end
