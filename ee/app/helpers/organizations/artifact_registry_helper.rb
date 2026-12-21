# frozen_string_literal: true

module Organizations
  module ArtifactRegistryHelper
    def artifact_registry_repositories_app_data(organization, slug, registry_status:, registry:)
      gitlab_com_subscriptions = ::GitlabSubscriptions::SubscriptionHelper.gitlab_com_subscription?
      billing_group = artifact_registry_billing_group(registry) if gitlab_com_subscriptions
      can_edit_billing = can_edit_artifact_registry_billing?(billing_group)

      {
        organization_gid: organization.to_global_id,
        slug: slug,
        base_path: artifact_registry_repositories_organization_path(organization, slug),
        client_base_url: artifact_registry_client_base_url,
        organization_access_path: readable_organization_access_path(organization),
        registry_status: registry_status,
        # Only GitLab.com subscriptions have usage limits, so only there does the
        # read-only alert name them beside the overage terms.
        gitlab_com_subscriptions: gitlab_com_subscriptions,
        can_renew_subscription: can_renew_artifact_registry_subscription?(gitlab_com_subscriptions, can_edit_billing),
        renew_subscription_url: artifact_registry_renew_subscription_url(billing_group),
        support_url: ::Gitlab::Saas.customer_support_url,
        lapse_docs_url: ::Emails::ArtifactRegistryPlanLapse::LAPSE_DOCS_URL
      }.to_json
    end

    def artifact_registry_setup_app_data(organization)
      {
        organization_path: organization.path,
        organization_gid: organization.to_global_id,
        client_base_url: artifact_registry_client_base_url
      }.to_json
    end

    private

    # Nil unless ArtifactRegistry::Configuration.configured?, which is the same predicate the
    # Artifact Registry routes gate on, so a view that renders always carries an origin rather
    # than composing a package-manager URL from a value the gate refused.
    def artifact_registry_client_base_url
      ::ArtifactRegistry::Configuration.client_base_url
    end

    def artifact_registry_billing_group(registry)
      return unless registry.is_a?(::ArtifactRegistry::NamespaceMapping::Registry)

      ::ArtifactRegistry::BillingAnchor.top_level_group(registry)
    end

    def can_edit_artifact_registry_billing?(billing_group)
      billing_group.present? && can?(current_user, :edit_billing, billing_group)
    end

    def can_renew_artifact_registry_subscription?(gitlab_com_subscriptions, can_edit_billing)
      return can_edit_billing if gitlab_com_subscriptions

      current_user.admin? # rubocop:disable Cop/UserAdmin -- Renewal guidance targets instance admins regardless of admin mode.
    end

    # @note Matches the plan-lapse emails, so the alert and the email open the same Customers Portal page.
    #   Only a billing editor gets the group's page, so the page data names the paying group to nobody else.
    def artifact_registry_renew_subscription_url(billing_group)
      url_helpers = ::Gitlab::Routing.url_helpers
      return url_helpers.subscription_portal_manage_url unless can_edit_artifact_registry_billing?(billing_group)

      url_helpers.subscription_portal_renew_subscription_url(billing_group.id)
    end

    def readable_organization_access_path(organization)
      return unless ::ArtifactRegistry::AccessManagerCheckService
        .can_view_organization_access?(current_user: current_user, organization: organization)

      artifact_registry_access_organization_path(organization)
    end
  end
end
