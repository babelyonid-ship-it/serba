# frozen_string_literal: true

module DuoChatPanel
  class TrialPendingComponent < ViewComponent::Base
    include DuoChatPanel::MfeData

    private

    def data
      {
        testid: 'duo-chat-panel-trial-pending',
        trial_pending: 'true',
        auto_expand: 'false'
      }.merge(mfe_data).compact
    end
  end
end
