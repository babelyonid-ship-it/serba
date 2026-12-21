# frozen_string_literal: true

module Ai
  module Governance
    module Integrations
      # Single source of truth for the AI > Integrations page and its sidebar item,
      # so the controller and the menu can't drift apart.
      class PageAvailability
        def initialize(group, user)
          @group = group
          @user = user
        end

        def available?
          compliance_api? || claude?
        end

        # @note No feature flag or top-level check here: the permission's policy already applies both.
        def compliance_api?
          Ability.allowed?(user, :read_anthropic_compliance_integration, group)
        end

        # @note This feature flag only hides the pages while they are built; access is the permission's call.
        def claude?
          ::Feature.enabled?(:ai_claude_integration_ui, group) &&
            Ability.allowed?(user, :read_ai_connector_installation, group)
        end

        private

        attr_reader :group, :user
      end
    end
  end
end
