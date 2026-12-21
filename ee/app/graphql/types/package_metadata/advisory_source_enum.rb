# frozen_string_literal: true

module Types
  module PackageMetadata
    class AdvisorySourceEnum < BaseEnum
      graphql_name 'PackageMetadataAdvisorySource'
      description 'Source of the package metadata advisory.'

      ::PackageMetadata::Enums.advisory_sources.each_key do |advisory_source| # rubocop:disable Gitlab/PackageMetadataBoundary -- Reads enum constants only, no PMDB query
        value advisory_source.underscore.upcase, value: advisory_source.to_s,
          description: "Advisory from #{advisory_source}"
      end
    end
  end
end
