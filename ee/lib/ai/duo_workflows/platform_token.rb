# frozen_string_literal: true

module Ai
  module DuoWorkflows
    # Shared so every audit event tags Duo Agent Platform tokens the same way.
    module PlatformToken
      VIA = 'duo_agent_platform'

      module_function

      def issued?(token_info)
        return false unless token_info.is_a?(Hash)

        Array(token_info[:token_scopes]).map(&:to_sym).include?(::Gitlab::Auth::AI_WORKFLOW)
      end
    end
  end
end
