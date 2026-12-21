# frozen_string_literal: true

module Gitlab
  module Mcp
    # Parse options on demand so tools/call can ignore an invalid toolsets header.
    class RequestOptions
      include ::Gitlab::Utils::StrongMemoize

      TOOLS_HEADER = 'X-Gitlab-Enabled-Mcp-Server-Tools'
      TOOLSETS_HEADER = 'X-Gitlab-Enabled-Mcp-Server-Toolsets'
      TOOL_NAME_PREFIX_HEADER = 'X-Gitlab-Mcp-Server-Tool-Name-Prefix'
      READ_ONLY_HEADER = 'X-Gitlab-Mcp-Server-Read-Only'

      def initialize(headers:, access_token:)
        @headers = headers
        @access_token = access_token
      end

      def allowed_tools
        header_value = headers[TOOLS_HEADER]
        return if header_value.blank?

        names = header_value.split(',').map(&:strip).reject(&:blank?)
        return if names.empty?

        names
      end
      strong_memoize_attr :allowed_tools

      def allowed_toolsets
        toolsets = ::Mcp::Tools::Toolsets.parse(headers[TOOLSETS_HEADER])
        return ::Mcp::Tools::Toolsets.defaults if toolsets.blank? && allowed_tools.blank?

        toolsets
      end
      strong_memoize_attr :allowed_toolsets

      def toolset_selection
        ::Mcp::Tools::Toolsets.selection(headers[TOOLSETS_HEADER])
      end
      strong_memoize_attr :toolset_selection

      def tool_name_prefix
        header_value = headers[TOOL_NAME_PREFIX_HEADER]
        return if header_value.blank?

        header_value[0, 32]
      end
      strong_memoize_attr :tool_name_prefix

      def read_only?
        header_value = headers[READ_ONLY_HEADER]
        return false if header_value.nil?

        case header_value.to_s.strip.downcase
        when 'true'
          true
        when 'false'
          false
        else
          raise ArgumentError, "#{READ_ONLY_HEADER} must be true or false"
        end
      end
      strong_memoize_attr :read_only?

      def include_named_unlisted?
        Array(access_token.scopes).map(&:to_sym).include?(::Gitlab::Auth::AI_WORKFLOW)
      end
      strong_memoize_attr :include_named_unlisted?

      private

      attr_reader :headers, :access_token
    end
  end
end
