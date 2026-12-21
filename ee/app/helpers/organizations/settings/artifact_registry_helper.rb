# frozen_string_literal: true

module Organizations
  module Settings
    module ArtifactRegistryHelper
      include ::Organizations::ArtifactRegistryHelper

      def artifact_registry_settings_app_data(organization)
        gitlab_com_subscriptions = ::GitlabSubscriptions::SubscriptionHelper.gitlab_com_subscription?
        if gitlab_com_subscriptions
          billing_group = artifact_registry_billing_group(organization.artifact_registry_namespace_mapping&.registry)
        end

        can_edit_billing = can_edit_artifact_registry_billing?(billing_group)

        {
          organization_gid: organization.to_global_id,
          client_base_url: artifact_registry_client_base_url,
          gitlab_com_subscriptions: gitlab_com_subscriptions,
          can_renew_subscription: can_renew_artifact_registry_subscription?(gitlab_com_subscriptions, can_edit_billing),
          renew_subscription_url: artifact_registry_renew_subscription_url(billing_group),
          support_url: ::Gitlab::Saas.customer_support_url,
          lapse_docs_url: ::Emails::ArtifactRegistryPlanLapse::LAPSE_DOCS_URL
        }.to_json
      end
    end
  end
end
