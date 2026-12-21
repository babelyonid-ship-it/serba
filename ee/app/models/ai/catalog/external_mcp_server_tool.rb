# frozen_string_literal: true

module Ai
  module Catalog
    class ExternalMcpServerTool < ApplicationRecord
      self.table_name = 'ai_catalog_external_mcp_server_tools'

      NAME_MAX_LENGTH = 255
      NAME_FORMAT = /\A[A-Za-z0-9_.-]+\z/
      DESCRIPTION_MAX_LENGTH = 2048

      belongs_to :namespace, optional: false
      belongs_to :mcp_server,
        class_name: 'Ai::Catalog::McpServer',
        foreign_key: :ai_catalog_mcp_server_id,
        inverse_of: false,
        optional: false

      validates :name, presence: true, length: { maximum: NAME_MAX_LENGTH }, format: { with: NAME_FORMAT },
        uniqueness: { scope: [:namespace_id, :ai_catalog_mcp_server_id] }
      validates :description, length: { maximum: DESCRIPTION_MAX_LENGTH }
      validate :namespace_can_hold_tools

      scope :for_namespace, ->(namespace) { where(namespace: namespace) }
      scope :for_server, ->(namespace, mcp_server) { where(namespace: namespace, mcp_server: mcp_server) }
      scope :without_names, ->(names) { where.not(name: names) }

      def self.valid_name?(name)
        name.is_a?(String) && name.length <= NAME_MAX_LENGTH && NAME_FORMAT.match?(name)
      end

      def self.clean_description(description)
        return unless description.is_a?(String)

        description.gsub(Gitlab::Unicode::DANGEROUS_CHARS, '').truncate(DESCRIPTION_MAX_LENGTH).presence
      end

      def self.namespace_can_hold_tools?(namespace, mcp_server)
        namespace.group_namespace? && namespace.root? && namespace.organization_id == mcp_server.organization_id
      end

      private

      def namespace_can_hold_tools
        return if namespace.nil? || mcp_server.nil?
        return if self.class.namespace_can_hold_tools?(namespace, mcp_server)

        errors.add(:namespace, 'must be a top-level group in the organization of the MCP server')
      end
    end
  end
end
