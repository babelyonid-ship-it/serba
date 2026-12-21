# frozen_string_literal: true

module EE
  module Organizations
    module OrganizationHelper
      extend ActiveSupport::Concern
      extend ::Gitlab::Utils::Override

      override :organization_show_app_data
      def organization_show_app_data(organization)
        data = ::Gitlab::Json.safe_parse(super)
        path = artifact_registry_overview_path(organization)
        data[:artifact_registry_path] = path if path

        data.to_json
      end

      override :organization_activity_app_data
      def organization_activity_app_data(organization)
        ::Gitlab::Json.safe_parse(super).merge(
          organization_activity_event_types: organization_activity_event_types
        ).to_json
      end

      override :organization_settings_general_app_data
      def organization_settings_general_app_data(organization)
        ::Gitlab::Json.safe_parse(super).merge(
          policy_store_experiment_available: organization.policy_store_experiment_available?,
          policy_store_experiment_enabled: organization.policy_store_experiment_enabled?
        ).to_json
      end

      private

      def artifact_registry_overview_path(organization)
        return unless artifact_registry_available?(organization)

        slug = organization.artifact_registry_resolved_slug
        return artifact_registry_repositories_organization_path(organization, slug) if slug

        artifact_registry_organization_index_path(organization) if can_set_up_artifact_central?(organization)
      end

      def artifact_registry_available?(organization)
        ::ArtifactRegistry::Configuration.configured? &&
          ::Feature.enabled?(:artifact_registry_ui, organization) &&
          can?(current_user, :read_artifact_central, organization)
      end

      # @note Mirrors the setup page's gates (ArtifactRegistryGating, then
      #   ArtifactRegistryController#handle_activation_state), so a setup link never ends in a 404 or 403.
      def can_set_up_artifact_central?(organization)
        artifact_registry_available?(organization) &&
          can?(current_user, :update_organization, organization) &&
          !organization.artifact_registry_activated?
      end

      override :organization_activity_event_types
      def organization_activity_event_types
        super.concat([
          {
            title: _('Epic'),
            value: EventFilter::EPIC
          }
        ]).sort_by { |event| event[:value] }
      end
    end
  end
end
