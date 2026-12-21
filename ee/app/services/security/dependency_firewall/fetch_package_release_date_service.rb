# frozen_string_literal: true

module Security
  module DependencyFirewall
    class FetchPackageReleaseDateService
      # @!attribute [r] status
      #   @return [Symbol] a {PackageMetadata::API::PackageVersion} status: :found, :unknown or :sync_pending
      # @!attribute [r] published_at
      #   @return [Time, nil] nil unless status is :found
      # @!attribute [r] lookup_failed
      #   @return [Boolean] true when PMDB could not answer, so the verdict must not be cached
      Result = Data.define(:status, :published_at, :lookup_failed) do
        def initialize(status:, published_at:, lookup_failed: false)
          super
        end

        # @return [Boolean]
        def known?
          status == :found && published_at.present?
        end

        # @param min_age [ActiveSupport::Duration]
        # @return [Boolean] true when the version is younger than min_age or its publish date is unknown
        def too_new?(min_age)
          return true unless known?

          published_at > min_age.ago
        end
      end

      def initialize(name:, purl_type:, version:)
        @name = name
        @purl_type = purl_type
        @version = version
      end

      # rubocop:disable Gitlab/PackageMetadataBoundary -- Reviewed PMDB reader, through PackageMetadata::API
      def execute
        key = ::PackageMetadata::API::PackageVersionKey.new(purl_type: purl_type, name: name, version: version)
        package_version = ::PackageMetadata::API.package_versions([key]).first

        Result.new(status: package_version.status, published_at: package_version.published_at)
      rescue ::PackageMetadata::API::Error => e
        # PMDB couldn't answer: follow age_unknown, as for a missing date
        # (https://gitlab.com/gitlab-org/gitlab/-/work_items/639687#note_4351360682)
        ::Gitlab::ErrorTracking.track_exception(e, purl_type: purl_type)

        Result.new(status: :unknown, published_at: nil, lookup_failed: true)
      end
      # rubocop:enable Gitlab/PackageMetadataBoundary

      private

      attr_reader :name, :purl_type, :version
    end
  end
end
