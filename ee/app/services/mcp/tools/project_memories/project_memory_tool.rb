# frozen_string_literal: true

module Mcp
  module Tools
    module ProjectMemories
      # Shared by the project memory GraphQL tools. Access, session and beta rules live in
      # Ai::ProjectMemories services behind the GraphQL API, so the tools only resolve the project.
      module ProjectMemoryTool
        extend ActiveSupport::Concern

        include ::Mcp::Tools::Concerns::ResourceFinder

        def governed_containers
          [project]
        end

        private

        # @note The mutations authorize before the service runs, so without this the writes would answer
        #   with GraphQL's generic "does not exist" while the reads give the service's no-access message.
        def process_result(result)
          return no_access_error if resource_access_denied?(result)

          super
        end

        def no_access_error
          ::Mcp::Tools::Base::Response.error(
            s_('AiProjectMemory|You do not have access to project memory in this project.'),
            reason: ::Mcp::Tools::Base::Response::Reason::UNAUTHORIZED
          )
        end

        def project
          @project ||= find_project!(params[:project_id].to_s)
        end

        def memories_response(data)
          ::Mcp::Tools::Base::Response.success([{ type: 'text', text: ::Gitlab::Json.dump(data) }], data)
        end
      end
    end
  end
end
