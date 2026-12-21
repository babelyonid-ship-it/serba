# frozen_string_literal: true

module DuoChatPanel
  # Decides which state GitLab Duo Chat is in for a user on a project or group.
  #
  # The one place that holds the order of the checks. DuoChatPanel::Component renders a component
  # per state and DuoChatPanel::UnavailableReason turns the state into the reason the API gives,
  # so the panel and the API cannot drift apart.
  #
  # The including class provides `user`, `project`, `group` and `controller_name`.
  module PanelState
    include DuoChatPanel::PanelCommon
    include DuoChatPanel::StartTrial
    include ::Gitlab::Utils::StrongMemoize

    private

    def panel_state
      # show_chat? returns true if the user has Duo access anywhere, but we need to show
      # the non-admin empty state when Duo is disabled on this specific container even if the user has
      # Duo access somewhere else. Therefore, show_duo_disabled_non_admin? needs to be checked first.
      if show_duo_disabled_non_admin?
        :duo_disabled_non_admin
      elsif show_identity_verification?
        :identity_verification
      elsif show_chat? || show_subscription_expired?
        :chat
      elsif show_trial_expired?
        :trial_expired
      elsif show_duo_disabled_admin?
        :duo_disabled_admin
      elsif can_start_trial?(user, source: duo_container.source)
        pending_trial? ? :trial_pending : :start_trial
      else
        :access_denied
      end
    end

    def show_chat?
      ::Gitlab::Llm::DuoChat.new(user: user).show_duo_entry_point?
    end

    def pending_trial?
      return false unless saas?

      root = (project || group)&.root_ancestor

      root.present? && GitlabSubscriptions::Trials::PendingTrialMarker.active?(root.id)
    end

    def show_trial_expired?
      if ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions)
        namespace = (project || group)&.root_ancestor
        return false unless namespace

        GitlabSubscriptions::Trials.free_plan_expired?(namespace)
      else
        GitlabSubscriptions::Trials.self_managed_non_dedicated_expired_ultimate_trial?(License.current)
      end
    end

    def show_subscription_expired?
      subscription_expired?(duo_container.source)
    end

    def show_identity_verification?
      return false unless duo_container.source&.persisted?
      return false unless duo_container.source.duo_features_enabled

      ::Ai::UserAuthorizer.for(user).dap_identity_verification_required?(duo_container.source)
    end

    def show_duo_disabled_non_admin?
      !!duo_container.persisted? && dap_disabled? && can_not_enable_duo?
    end

    # @note Dedicated gets no trial CTA, so send the people who can act about it to Duo settings.
    #   Deliberately does not check dap_disabled?: one state covers both the container toggle and a
    #   seat gap, until https://gitlab.com/gitlab-org/gitlab/-/issues/618009 splits them.
    def show_duo_disabled_admin?
      return false unless skip_trial_experience?

      duo_container.admin_duo_settings_path(user).present?
    end

    def dap_disabled?
      !duo_container.duo_features_enabled
    end

    def can_not_enable_duo?
      !duo_container.user_can_admin?(user)
    end

    def duo_container
      DuoChatPanel::Container.new(
        project: project, group: group, user: user, controller_name: controller_name
      )
    end
    strong_memoize_attr :duo_container
  end
end
