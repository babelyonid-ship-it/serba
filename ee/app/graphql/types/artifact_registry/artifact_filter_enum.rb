# frozen_string_literal: true

module Types
  module ArtifactRegistry
    class ArtifactFilterEnum < BaseEnum
      graphql_name 'ArtifactCentralArtifactFilter'
      description 'Filter on the packages or images list of an Artifact Central repository.'

      value 'NAME', value: :search, description: 'Name search, sent as `search`.'
      value 'PUBLISHED', value: :published,
        description: 'Publish date range, sent as `createdAfter` and `createdBefore`.'
      value 'LAST_DOWNLOADED', value: :last_downloaded,
        description: 'Last download cutoff, sent as `lastDownloadedBefore`.'
      value 'SIZE', value: :size, description: 'Size range, sent as `sizeMin` and `sizeMax`. Packages only.'
    end
  end
end
