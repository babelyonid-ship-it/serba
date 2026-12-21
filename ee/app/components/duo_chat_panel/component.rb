# frozen_string_literal: true

module DuoChatPanel
  class Component < ViewComponent::Base
    include DuoChatPanel::PanelState

    def initialize(user:, project:, group:, controller_name: nil)
      @user = user
      @project = project
      @group = group
      @controller_name = controller_name
    end

    def render?
      # never_on hides every Duo state, including the trial and disabled ones.
      user.present? && !::Gitlab::CurrentSettings.duo_never_on?
    end

    private

    attr_reader :user, :project, :group, :controller_name

    def component_instance
      @component_instance ||=
        case panel_state
        when :duo_disabled_non_admin then DuoDisabledNonAdminComponent.new(container: duo_container, user: user)
        when :identity_verification then IdentityVerificationComponent.new(container: duo_container, user: user)
        when :chat then ChatComponent.new(container: duo_container, user: user)
        when :trial_expired then TrialExpiredComponent.new(container: duo_container, user: user)
        when :duo_disabled_admin then DuoDisabledAdminComponent.new(container: duo_container, user: user)
        when :trial_pending then TrialPendingComponent.new
        when :start_trial then StartTrialComponent.new(container: duo_container, user: user)
        else AccessDeniedComponent.new(container: duo_container, user: user)
        end
    end
  end
end
