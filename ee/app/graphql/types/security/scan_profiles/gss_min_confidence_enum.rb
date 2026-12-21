# frozen_string_literal: true

module Types
  module Security
    module ScanProfiles
      class GssMinConfidenceEnum < BaseEnum
        graphql_name 'SecurityScanProfileGssMinConfidence'
        description 'Minimum confidence level of findings reported by GitLab Secret Scanning.'

        value 'LOW', value: 'low', description: 'Report findings of any confidence.',
          experiment: { milestone: '19.8' }
        value 'MEDIUM', value: 'medium', description: 'Report findings of medium or high confidence.',
          experiment: { milestone: '19.8' }
        value 'HIGH', value: 'high', description: 'Report only findings of high confidence.',
          experiment: { milestone: '19.8' }
      end
    end
  end
end
