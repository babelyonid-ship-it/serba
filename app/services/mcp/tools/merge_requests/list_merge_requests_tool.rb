# frozen_string_literal: true

module Mcp
  module Tools
    module MergeRequests
      class ListMergeRequestsTool < Mcp::Tools::Base::GraphqlTool
        include Mcp::Tools::Concerns::ResourceFinder
        include Mcp::Tools::Concerns::UrlParser
        include Mcp::Tools::Concerns::CursorPagination

        PARENT_PARAMS = %i[url project_id group_id].freeze
        LIST_QUERY = load_graphql('merge_requests/list_merge_requests.query.graphql')
        CURRENT_USER_QUERY = load_graphql('merge_requests/list_current_user_merge_requests.query.graphql')
        USER_SCOPES = {
          'created_by_me' => {
            variable: :authored,
            field: 'authoredMergeRequests',
            own_filter: :author_username
          },
          'assigned_to_me' => {
            variable: :assigned,
            field: 'assignedMergeRequests',
            own_filter: :assignee_username
          },
          'review_requested' => {
            variable: :reviewRequested,
            field: 'reviewRequestedMergeRequests',
            own_filter: :reviewer_username
          }
        }.freeze

        register_version VERSIONS[:v0_1_0], {}

        def graphql_operation
          user_scoped? ? CURRENT_USER_QUERY : LIST_QUERY
        end

        def governed_containers
          user_scoped? ? [] : [resolved_parent[:record]]
        end

        def build_variables
          people = scoped_people

          if people[:reviewer] && params[:reviewer_wildcard_id]
            raise ArgumentError,
              'reviewer_wildcard_id cannot be combined with reviewer_username or scope review_requested'
          end

          {
            **parent_variables,
            authorUsername: people[:author],
            assigneeUsername: people[:assignee],
            reviewerUsername: people[:reviewer],
            reviewerWildcardId: params[:reviewer_wildcard_id],
            state: params[:state],
            milestoneTitle: params[:milestone],
            labelName: split_labels(params[:labels]),
            search: params[:search],
            **resolve_pagination_direction
          }.compact
        end

        private

        def parent_variables
          return resolved_parent_variables unless user_scoped?

          reject_own_role_filter!
          USER_SCOPES.to_h { |scope, config| [config[:variable], scope == params[:scope]] }
        end

        def resolved_parent_variables
          parent = resolved_parent
          { fullPath: parent[:full_path], isProject: parent[:type] == :project }
        end

        def reject_own_role_filter!
          filter = USER_SCOPES.fetch(params[:scope])[:own_filter]
          return if params[filter].blank?

          raise ArgumentError, "#{filter} cannot be combined with scope #{params[:scope]} " \
            'unless url, project_id, or group_id is given'
        end

        def user_scoped?
          params[:scope].present? && PARENT_PARAMS.none? { |key| params[key].present? }
        end

        def resolved_parent
          @resolved_parent ||= resolve_parent
        end

        def resolve_parent
          provided = PARENT_PARAMS.select { |key| params[key].present? }

          unless provided.one?
            raise ArgumentError,
              'Provide exactly one of: url, project_id, or group_id. ' \
                'To list your own merge requests across all projects, omit all three and set scope.'
          end

          type, identifier = parent_type_and_identifier(provided.first)
          parent = find_parent_by_id_or_path!(type, identifier)

          { type: type, full_path: parent.full_path, record: parent }
        end

        def parent_type_and_identifier(provided_param)
          case provided_param
          when :url
            parsed = parse_parent_url(params[:url])
            [parsed[:type], parsed[:path]]
          when :project_id
            [:project, params[:project_id]]
          when :group_id
            [:group, params[:group_id]]
          end
        end

        def scoped_people
          author = params[:author_username]
          assignee = params[:assignee_username]
          reviewer = params[:reviewer_username]

          case params[:scope]
          when 'created_by_me'
            author ||= current_user&.username
          when 'assigned_to_me'
            assignee ||= current_user&.username
          when 'review_requested'
            reviewer ||= current_user&.username
          end

          { author: author, assignee: assignee, reviewer: reviewer }
        end

        # Splitting on ',' is lossless because BaseLabel forbids commas in label titles.
        def split_labels(labels)
          return if labels.blank?

          labels.split(',').map(&:strip).reject(&:blank?).presence
        end

        def process_result(result)
          processed_result = super
          return processed_result if processed_result[:isError]

          root = user_scoped? ? USER_SCOPES.fetch(params[:scope])[:field] : 'mergeRequests'
          merge_requests = processed_result[:structuredContent][root]
          return ::Mcp::Tools::Base::Response.error('Operation returned no data') unless merge_requests

          Array(merge_requests['nodes']).each do |node|
            node['labels'] = Array(node.dig('labels', 'nodes')).map { |label| label['title'] }
          end

          formatted_content = [{ type: 'text', text: Gitlab::Json.dump(merge_requests) }]
          ::Mcp::Tools::Base::Response.success(formatted_content, merge_requests)
        end

        def resource_not_found_error
          return super if user_scoped?

          ::Mcp::Tools::Base::Response.error(
            "#{resolved_parent[:type].to_s.capitalize} not found or inaccessible",
            reason: ::Mcp::Tools::Base::Response::Reason::NOT_FOUND
          )
        end
      end
    end
  end
end
