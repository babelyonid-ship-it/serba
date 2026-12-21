# frozen_string_literal: true

module Types
  module Security
    module ScanProfiles
      class SecretDetectionConfigurationInputType < BaseInputObject
        graphql_name 'SecurityScanProfileSecretDetectionConfigurationInput'
        description 'Configuration for a secret detection scan profile.'

        argument :secure_analyzers_prefix, GraphQL::Types::String,
          required: false,
          experiment: { milestone: '19.3' },
          description: 'Prefix for the container registry from which the analyzer image is pulled.'

        argument :image_suffix, ::Types::Security::ScanProfiles::ImageSuffixEnum,
          required: false,
          experiment: { milestone: '19.3' },
          description: 'Suffix appended to the analyzer image name.'

        argument :historic_scan, GraphQL::Types::Boolean,
          required: false,
          experiment: { milestone: '19.3' },
          description: 'Whether to scan the full git history instead of only the current state.'

        argument :log_options, GraphQL::Types::String,
          required: false,
          experiment: { milestone: '19.3' },
          description: 'Options passed to git log to control the commit range scanned.'

        argument :excluded_paths, [GraphQL::Types::String],
          required: false,
          experiment: { milestone: '19.3' },
          description: 'Glob paths excluded from the scan.'

        argument :ruleset_git_reference, GraphQL::Types::String,
          required: false,
          experiment: { milestone: '19.3' },
          description: 'Git reference of the remote ruleset configuration to use.'

        argument :enable_gss, GraphQL::Types::Boolean,
          required: false,
          experiment: { milestone: '19.8' },
          description: 'Whether to run the GitLab Secret Scanning analyzer instead of the default analyzer.'

        argument :gss_enable_generic_secrets, GraphQL::Types::Boolean,
          required: false,
          experiment: { milestone: '19.8' },
          description: 'Whether GitLab Secret Scanning detects generic secrets.'

        argument :gss_min_confidence, ::Types::Security::ScanProfiles::GssMinConfidenceEnum,
          required: false,
          experiment: { milestone: '19.8' },
          description: 'Minimum confidence level of findings reported by GitLab Secret Scanning.'

        argument :gss_analyzer_version, GraphQL::Types::String,
          required: false,
          experiment: { milestone: '19.8' },
          description: 'Version tag of the GitLab Secret Scanning analyzer image.'

        argument :runner_tags, [GraphQL::Types::String],
          required: false,
          experiment: { milestone: '19.7' },
          validates: {
            length: {
              maximum: ::Security::ScanProfiles::Configuration::CiTags::LIMIT,
              too_long: ::Security::ScanProfiles::Configuration::CiTags::TOO_MANY_MESSAGE
            }
          },
          description: 'Runner tags to set on the jobs the profile injects. ' \
            "Maximum of #{::Security::ScanProfiles::Configuration::CiTags::LIMIT} tags, " \
            "up to #{::Security::ScanProfiles::Configuration::CiTags::MAX_LENGTH} characters each. " \
            'Commas and CI/CD variable references are not allowed.'
      end
    end
  end
end
