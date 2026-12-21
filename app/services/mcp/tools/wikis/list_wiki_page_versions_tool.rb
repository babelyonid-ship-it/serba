# frozen_string_literal: true

module Mcp
  module Tools
    module Wikis
      class ListWikiPageVersionsTool < Mcp::Tools::Base::GraphqlTool
        extend ::Gitlab::Utils::Override
        include Mcp::Tools::Concerns::ResourceFinder
        include Mcp::Tools::Concerns::CursorPagination

        PARENT_PARAMS = %i[project_id group_id].freeze

        register_version VERSIONS[:v0_1_0], {
          graphql_operation: load_graphql('wikis/list_wiki_page_versions.query.graphql')
        }

        def governed_containers
          [project, group]
        end

        override :execute
        def execute
          return wiki_unavailable_error if group_request? && !group_wikis_supported?

          super
        end

        def build_variables
          {
            slug: params[:slug],
            projectId: project&.to_global_id&.to_s,
            namespaceId: group&.to_global_id&.to_s,
            first: paginated_first,
            after: params[:after]
          }.compact
        end

        private

        def container_param
          provided = PARENT_PARAMS.select { |key| params[key].present? }

          raise ArgumentError, 'Provide exactly one of: project_id or group_id' unless provided.one?

          provided.first
        end

        def group_request?
          container_param == :group_id
        end

        # @note EE overrides this because group wikis are an EE feature.
        def group_wikis_supported?
          false
        end

        def project
          return unless container_param == :project_id

          @project ||= find_project!(params[:project_id])
        end

        def group
          return unless container_param == :group_id

          @group ||= find_group!(params[:group_id])
        end

        def wiki_unavailable_error
          ::Mcp::Tools::Base::Response.error(
            'Group wikis are not available on this instance. Use project_id to list versions of a project wiki.',
            reason: ::Mcp::Tools::Base::Response::Reason::BAD_REQUEST
          )
        end

        def process_result(result)
          processed_result = super

          return processed_result if processed_result[:isError]

          versions = processed_result.dig(:structuredContent, 'versions')
          return resource_not_found_error if versions.nil?

          page_info = versions['pageInfo'] || {}
          structured_content = {
            items: serialize_versions(versions['nodes'] || []),
            metadata: {
              end_cursor: page_info['endCursor']
            }
          }

          formatted_content = [{ type: 'text', text: Gitlab::Json.dump(structured_content) }]
          ::Mcp::Tools::Base::Response.success(formatted_content, structured_content)
        end

        def serialize_versions(nodes)
          nodes.map do |node|
            {
              'sha' => node['sha'],
              'authored_date' => node['authoredDate'],
              'author_name' => node['authorName'],
              'message' => node['message'],
              'author' => node['author']&.slice('username')
            }
          end
        end

        def resource_not_found_error
          ::Mcp::Tools::Base::Response.error(
            "Wiki page '#{params[:slug]}' not found, or you do not have access to it.",
            reason: ::Mcp::Tools::Base::Response::Reason::NOT_FOUND
          )
        end
      end
    end
  end
end

Mcp::Tools::Wikis::ListWikiPageVersionsTool.prepend_mod
