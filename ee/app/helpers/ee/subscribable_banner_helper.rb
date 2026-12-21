# frozen_string_literal: true

module EE
  module SubscribableBannerHelper
    extend ::Gitlab::Utils::Override
    include ::Gitlab::Utils::StrongMemoize
    include ::ButtonHelper

    def gitlab_subscription_or_license
      return decorated_subscription if display_subscription_banner?

      License.current
    end

    def gitlab_subscription_message_or_license_message
      expiring_subscription_message.message
    end

    def gitlab_subscription_subject_or_license_subject
      expiring_subscription_message.subject
    end

    def gitlab_subscription_audience_or_license_audience
      expiring_subscription_message.audience_message
    end

    override :display_subscription_banner!
    def display_subscription_banner!
      @display_subscription_banner = true
    end

    def renew_subscription_path
      return plan_renew_url(current_namespace) if decorated_subscription

      ::Gitlab::Routing.url_helpers.subscription_portal_manage_url
    end

    def upgrade_subscription_path
      ::Gitlab::Routing.url_helpers.subscription_portal_manage_url
    end

    def link_to_button_style(path:, track_property:)
      link_button_to(
        _('Renew subscription'), path, class: 'gl-mr-3 gl-mb-2', variant: :confirm, size: :small,
        referrerpolicy: 'no-referrer-when-downgrade',
        data: { track_event: 'click_text', track_label: 'subscribable_action', track_property: track_property }
      )
    end

    private

    def current_namespace
      @project&.namespace || @group
    end

    def license_message(
      signed_in: signed_in?,
      notify_as_admin: current_user&.admin?, # rubocop:disable Cop/UserAdmin -- notify admins regardless of admin mode
      license: License.current,
      force_notification: false
    )
      ::Gitlab::ExpiringSubscriptionMessage.new(
        subscribable: license,
        signed_in: signed_in,
        notify_as_admin: notify_as_admin,
        force_notification: force_notification
      ).message
    end

    # @note Memoized so the banner's message, subject and audience line share one object.
    def expiring_subscription_message
      if display_subscription_banner?
        entity = @project || @group

        ::Gitlab::ExpiringSubscriptionMessage.new(
          subscribable: decorated_subscription,
          signed_in: signed_in?,
          notify_as_admin: can?(current_user, :edit_billing, entity.root_ancestor),
          namespace: current_namespace
        )
      else
        ::Gitlab::ExpiringSubscriptionMessage.new(
          subscribable: License.current,
          signed_in: signed_in?,
          notify_as_admin: current_user&.admin? # rubocop:disable Cop/UserAdmin -- notify admins regardless of admin mode
        )
      end
    end
    strong_memoize_attr :expiring_subscription_message

    def decorated_subscription
      entity = @project || @group
      return unless entity && entity.persisted?

      subscription = entity.root_ancestor.gitlab_subscription

      return unless subscription

      ::SubscriptionPresenter.new(subscription)
    end
    strong_memoize_attr :decorated_subscription

    def display_subscription_banner?
      @display_subscription_banner && ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions)
    end
  end
end
