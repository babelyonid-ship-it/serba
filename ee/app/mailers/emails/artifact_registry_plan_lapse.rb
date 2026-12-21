# frozen_string_literal: true

module Emails # rubocop:disable Gitlab/BoundedContexts -- Existing module
  # Plan-lapse notices for Artifact Central. The billing-state driver sends them
  # (gitlab-org/ops/artifact-registry#2140) and decides the recipients.
  # `suspension_date` (a Date or a String) is the first read-only day. `group_id` is
  # the billed top-level group on GitLab.com, and nil on Self-Managed and Dedicated.
  module ArtifactRegistryPlanLapse
    # rubocop:disable Gitlab/DocumentationLinks/HardcodedUrl -- AC docs are published from the artifact-registry repository, not doc/
    LAPSE_DOCS_URL = 'https://docs.gitlab.com/artifact-central/#subscription-expiry-and-renewal'
    # rubocop:enable Gitlab/DocumentationLinks/HardcodedUrl

    def artifact_registry_plan_lapsed_email(organization_id, user_id, suspension_date, group_id = nil)
      @suspension_date = suspension_date.to_date

      artifact_registry_plan_lapse_email(organization_id, user_id, group_id) do
        s_('ArtifactRegistry|Your GitLab subscription no longer includes Artifact Central')
      end
    end

    def artifact_registry_suspended_email(organization_id, user_id, group_id = nil)
      artifact_registry_plan_lapse_email(organization_id, user_id, group_id) do
        s_('ArtifactRegistry|Artifact Central is now read-only')
      end
    end

    private

    def artifact_registry_plan_lapse_email(organization_id, user_id, group_id)
      @organization = ::Organizations::Organization.find_by_id(organization_id)
      @user = ::User.find_by_id(user_id)
      return unless @organization && @user
      return unless ::Ability.allowed?(@user, :receive_notifications)

      if group_id
        @group = ::Group.find_by_id(group_id)
        return unless @group

        @renew_url = ::Gitlab::Routing.url_helpers.subscription_portal_renew_subscription_url(@group.id)
      else
        @renew_url = ::Gitlab::Routing.url_helpers.subscription_portal_manage_url
      end

      @docs_url = LAPSE_DOCS_URL

      # The subject is built before mail_with_locale switches locale, so build it in the recipient's.
      ::Gitlab::I18n.with_user_locale(@user) do
        email_with_layout(to: @user.notification_email_or_default, subject: subject_with_prefix_and_suffix([yield]))
      end
    end
  end
end
