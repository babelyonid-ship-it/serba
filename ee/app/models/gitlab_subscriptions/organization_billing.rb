# frozen_string_literal: true

module GitlabSubscriptions
  module OrganizationBilling
    TRIAL_PLANS = (
      ::GitlabSubscriptions::SystemDefined::Plan::FREE_TRIAL_PLANS |
      ::GitlabSubscriptions::SystemDefined::Plan::ULTIMATE_TRIAL_PLANS
    ).freeze

    # Gates GitLab Credits usage and caps only, not organization billing as a whole
    # (see .nominated?). Policies check this, so keep it fail-closed.
    def self.credits_active?(organization)
      nominated?(organization) && organization.billing_namespace.gitlab_credits_entitled?
    end

    # The nominated group belongs to the Organization, whatever its plan. A Free
    # nominated group is how an Organization makes its first purchase.
    def self.nominated?(organization)
      return false unless ::Feature.enabled?(:organization_billing, organization)

      namespace = organization.billing_namespace
      !!namespace&.group_namespace? && namespace.organization_id == organization.id
    end

    # @note Without a nominated group, falls back to the Organization's only top-level group.
    def self.billing_page_namespace(organization)
      return unless ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions)

      ::Gitlab::SafeRequestStore.fetch("organizations:#{organization.id}:billing_page_namespace") do
        nominated?(organization) ? organization.billing_namespace : single_top_level_group(organization)
      end
    end

    # @note The Organization billing page is not available while its group is on a trial.
    def self.trialling?(organization)
      TRIAL_PLANS.include?(billing_page_namespace(organization)&.actual_plan_name)
    end

    def self.top_tier?(organization)
      ::GitlabSubscriptions::SystemDefined::Plan::TOP_PLANS.include?(
        billing_page_namespace(organization)&.actual_plan_name
      )
    end

    def self.single_top_level_group(organization)
      groups = organization.groups.top_level.limit(2).to_a
      groups.first if groups.one?
    end
    private_class_method :single_top_level_group

    # The nominated group when organization_billing is enabled, otherwise nil. Cached per request.
    def self.billing_namespace(organization)
      return if organization.default?

      ::Gitlab::SafeRequestStore.fetch(billing_namespace_store_key(organization.id)) do
        organization.billing_namespace if ::Feature.enabled?(:organization_billing, organization)
      end
    end

    # @note Only active owners, so blocked or deactivated owners get no billing email.
    def self.owners_emails(organization)
      # rubocop:disable Database/AvoidUsingPluckWithoutLimit -- few owners, and not used with an IN clause
      ::User.id_in(::Organizations::OrganizationUser.owner_user_ids(organization)).active.pluck(:email)
      # rubocop:enable Database/AvoidUsingPluckWithoutLimit
    end

    # @note Who billing emails about an Organization's pool go to: its active owners, or the nominated group's owners
    #   when it has none. The caller passes the pool's Organization, as a nominated group that has moved keeps the
    #   billing link, and its owners are then no fallback. An empty result leaves the fallback to the caller.
    def self.notification_emails(organization, billing_namespace)
      emails = owners_emails(organization)
      return emails if emails.present?
      return [] unless billing_namespace.organization_id == organization.id

      billing_namespace.owners_emails
    end

    def self.billing_namespace_store_key(organization_id)
      "organizations:#{organization_id}:billing_namespace"
    end
  end
end
