# frozen_string_literal: true

module DuoChatPanel
  # Why GitLab Duo Chat is unavailable to a user on a project or group, for clients that cannot
  # read the panel's server-rendered state (GraphQL `duoChatUnavailableReason`).
  #
  # Follows the panel: the states and their order come from DuoChatPanel::PanelState, and the
  # :chat state is split the way the panel's frontend splits it
  # (duo_agentic_chat_blocked_state_view.vue). Returns nil when no blocking state applies.
  class UnavailableReason
    include DuoChatPanel::PanelState
    include ::Gitlab::Utils::StrongMemoize

    def initialize(user:, project: nil, group: nil)
      @user = user
      @project = project
      @group = group
    end

    def execute
      return unless user
      # The panel does not render at all when GitLab Duo is turned off for the instance.
      return :duo_turned_off if ::Gitlab::CurrentSettings.duo_never_on?

      case panel_state
      when :duo_disabled_non_admin then :duo_turned_off
      when :identity_verification then :identity_verification_required
      when :chat then chat_blocked_reason
      when :trial_expired then :trial_expired
      # The panel sends an administrator to the settings for a turned-off setting and for a
      # missing seat alike. Only the first is a setting that is turned off.
      when :duo_disabled_admin then dap_disabled? ? :duo_turned_off : :access_denied
      when :trial_pending then :trial_pending
      # Includes :start_trial. No reason exists only to offer a trial or a purchase.
      else :access_denied
      end
    end

    private

    attr_reader :user, :project, :group

    # @note An API client names the project or group itself, so no page narrows the scope.
    def controller_name; end

    # @note The panel renders the chat component in these cases and its frontend picks the empty state.
    def chat_blocked_reason
      if subscription_expired?(duo_container.record)
        :subscription_expired
      elsif duo_chat.chat_disabled_reason
        :duo_turned_off
      elsif default_namespace_missing?
        :default_namespace_missing
      end
    end

    def default_namespace_missing?
      saas? && !duo_container.persisted? && !duo_chat.default_duo_namespace_check_passes?
    end

    def duo_chat
      ::Gitlab::Llm::DuoChat.new(user: user, container: duo_container.record)
    end
    strong_memoize_attr :duo_chat
  end
end
