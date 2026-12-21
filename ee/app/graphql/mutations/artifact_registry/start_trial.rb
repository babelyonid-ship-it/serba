# frozen_string_literal: true

module Mutations
  module ArtifactRegistry
    class StartTrial < Base
      graphql_name 'ArtifactCentralStartTrial'
      description 'Starts the Artifact Central trial of the current organization. Requires an organization owner. ' \
        'On GitLab Self-Managed and GitLab Dedicated, starts the trial of the whole instance and requires an ' \
        'administrator. On GitLab.com, the organization must have exactly one top-level group. Returns a ' \
        'resource-not-available error if the `artifact_registry_ui` or ' \
        '`artifact_registry_trial` feature flag is disabled.'

      # The payload's TrialType requires read_artifact_central_trial, so a token
      # without it would get a silent null trial after a successful start.
      authorize_granular_token permissions: [:start_artifact_central_trial, :read_artifact_central_trial],
        boundary: :instance, boundary_type: :instance

      field :trial, ::Types::ArtifactRegistry::TrialType,
        null: true,
        experiment: { milestone: '19.7' },
        description: 'Trial after it started. Null when the trial did not start, or when it started but ' \
          'CustomersDot does not report it yet. Read `organization.artifactCentralTrial` again in that case.'

      private

      # @note Starting a trial bills the organization, so the base's read floor is raised to the start ability.
      def ensure_artifact_registry_available!
        organization = artifact_registry_organization

        raise_resource_not_available_error! unless artifact_registry_enabled? &&
          ::Feature.enabled?(:artifact_registry_trial, organization) &&
          Ability.allowed?(current_user, :start_artifact_central_trial, organization)
      end

      def resolve_artifact_registry
        response = ::ArtifactRegistry::StartTrialService.new(
          organization: artifact_registry_organization, current_user: current_user
        ).execute

        unless response.success?
          errors << response.message
          return { trial: nil }
        end

        return { trial: nil } if response.payload[:status].nil?

        {
          trial: ::Types::ArtifactRegistry::TrialType::Adapter.new(
            status: response.payload[:status], organization: artifact_registry_organization
          )
        }
      end
    end
  end
end
