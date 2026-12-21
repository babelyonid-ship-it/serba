# frozen_string_literal: true

module Ai
  module FileAttachments
    # The flag gates everything. Then, on GitLab.com, the top-level group decides,
    # failing closed without one. Elsewhere the instance setting decides.
    def self.allowed?(namespace, user:)
      return false unless ::Feature.enabled?(:dap_web_chat_file_attachments, user)

      if ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions)
        !!namespace&.root_ancestor&.duo_workflow_file_attachments_enabled
      else
        ::Ai::Setting.for_current_or_default_organization.duo_workflow_file_attachments_enabled
      end
    end

    def self.mcp_images_allowed?(namespace, user:)
      ::Feature.enabled?(:dap_tool_image_input, user) &&
        ::Feature.enabled?(:forward_dap_mcp_images_in_workhorse, user) &&
        allowed?(namespace, user: user)
    end
  end
end
