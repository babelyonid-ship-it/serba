# frozen_string_literal: true

module API
  module WorkItems
    class ResourceLabelEvents < ::API::Base
      include APIGuard

      allow_access_with_scope :ai_workflows, if: ->(request) { request.get? || request.head? }

      before { authenticate! }
      before { check_work_item_rest_api_feature_flag! }

      feature_category :portfolio_management
      urgency :low

      helpers ::API::Helpers::WorkItems::Authorization
      helpers ::API::Helpers::WorkItems::CursorPagination
      helpers ::API::Helpers::WorkItems::Preloads
      helpers ::API::Helpers::WorkItems::Rendering

      helpers do
        params :label_events_list_params do
          requires :work_item_iid, type: Integer, desc: 'The internal ID of the work item'
          use :work_items_cursor_pagination_params
        end

        params :label_event_params do
          requires :work_item_iid, type: Integer, desc: 'The internal ID of the work item'
          requires :event_id, type: Integer, desc: 'The ID of the label event'
        end

        def readable_label_events(events)
          ::ResourceLabelEvent.preload_label_subjects(events)

          events.select { |event| can?(current_user, :read_resource_label_event, event) }
        end

        def render_label_events_for(work_item)
          authorize_work_item_feature!(work_item)
          check_pagination_param!

          # The keyset pager reads order_by and sort from the request and defaults sort to desc.
          # ResourceLabelEvent only supports id asc, so any other order would return 405.
          params[:order_by] = 'id'
          params[:sort] = 'asc'

          events = paginate_with_keyset_cursor(::WorkItems::ResourceLabelEventsFinder.new(work_item).execute)

          present readable_label_events(events), with: ::API::Entities::ResourceLabelEvent
        end

        def render_label_event_for(work_item, event_id)
          authorize_work_item_feature!(work_item)

          event = ::WorkItems::ResourceLabelEventsFinder.new(work_item, id: event_id).execute.first
          not_found!('ResourceLabelEvent') unless event && readable_label_events([event]).any?

          present event, with: ::API::Entities::ResourceLabelEvent
        end
      end

      resource :namespaces do
        params do
          requires :id, types: [String, Integer], desc: 'ID or URL-encoded path of the namespace.'
        end

        namespace ':id/-/work_items', requirements: { id: FULL_PATH_ID_REQUIREMENT } do
          desc 'List label events of a work item.' do
            detail 'This feature was introduced in GitLab 19.8. ' \
              'Get a paginated list of label events for a work item in a namespace, ordered by ID. ' \
              'Project and group namespaces are supported.'
            success ::API::Entities::ResourceLabelEvent
            failure FAILURE_RESPONSES
            is_array true
            tags WORK_ITEMS_TAGS
          end
          params do
            use :label_events_list_params
          end
          route_setting :lifecycle, :beta
          route_setting :authorization,
            permissions: :read_work_item,
            boundary: -> { namespace_path_boundary },
            boundaries: [{ boundary_type: :group }, { boundary_type: :project }]
          get ':work_item_iid/resource_label_events' do
            render_label_events_for(work_item_for_namespace!(params[:id], params[:work_item_iid]))
          end

          desc 'Get a label event of a work item.' do
            detail 'This feature was introduced in GitLab 19.8. ' \
              'Get a single label event for a work item in a namespace. ' \
              'Project and group namespaces are supported.'
            success ::API::Entities::ResourceLabelEvent
            failure FAILURE_RESPONSES
            tags WORK_ITEMS_TAGS
          end
          params do
            use :label_event_params
          end
          route_setting :lifecycle, :beta
          route_setting :authorization,
            permissions: :read_work_item,
            boundary: -> { namespace_path_boundary },
            boundaries: [{ boundary_type: :group }, { boundary_type: :project }]
          get ':work_item_iid/resource_label_events/:event_id' do
            render_label_event_for(work_item_for_namespace!(params[:id], params[:work_item_iid]), params[:event_id])
          end
        end
      end

      resource :projects do
        params do
          requires :id, types: [String, Integer], desc: 'The ID or URL-encoded path of the project'
        end

        namespace ':id/-/work_items', requirements: { id: FULL_PATH_ID_REQUIREMENT } do
          desc 'List label events of a work item in a project.' do
            detail 'This feature was introduced in GitLab 19.8. ' \
              'Get a paginated list of label events for a work item in a project, ordered by ID.'
            success ::API::Entities::ResourceLabelEvent
            failure FAILURE_RESPONSES
            is_array true
            tags WORK_ITEMS_TAGS
          end
          params do
            use :label_events_list_params
          end
          route_setting :lifecycle, :beta
          route_setting :authorization,
            permissions: :read_work_item,
            boundary_type: :project,
            boundary_param: :id
          get ':work_item_iid/resource_label_events' do
            render_label_events_for(work_item_for!(user_project, params[:work_item_iid]))
          end

          desc 'Get a label event of a work item in a project.' do
            detail 'This feature was introduced in GitLab 19.8. ' \
              'Get a single label event for a work item in a project.'
            success ::API::Entities::ResourceLabelEvent
            failure FAILURE_RESPONSES
            tags WORK_ITEMS_TAGS
          end
          params do
            use :label_event_params
          end
          route_setting :lifecycle, :beta
          route_setting :authorization,
            permissions: :read_work_item,
            boundary_type: :project,
            boundary_param: :id
          get ':work_item_iid/resource_label_events/:event_id' do
            render_label_event_for(work_item_for!(user_project, params[:work_item_iid]), params[:event_id])
          end
        end
      end

      resource :groups do
        params do
          requires :id, types: [String, Integer], desc: 'The ID or URL-encoded path of the group'
        end

        namespace ':id/-/work_items', requirements: { id: FULL_PATH_ID_REQUIREMENT } do
          desc 'List label events of a work item in a group.' do
            detail 'This feature was introduced in GitLab 19.8. ' \
              'Get a paginated list of label events for a work item in a group, ordered by ID.'
            success ::API::Entities::ResourceLabelEvent
            failure FAILURE_RESPONSES
            is_array true
            tags WORK_ITEMS_TAGS
          end
          params do
            use :label_events_list_params
          end
          route_setting :lifecycle, :beta
          route_setting :authorization,
            permissions: :read_work_item,
            boundary_type: :group,
            boundary_param: :id
          get ':work_item_iid/resource_label_events' do
            render_label_events_for(work_item_for!(find_group!(params[:id]), params[:work_item_iid]))
          end

          desc 'Get a label event of a work item in a group.' do
            detail 'This feature was introduced in GitLab 19.8. ' \
              'Get a single label event for a work item in a group.'
            success ::API::Entities::ResourceLabelEvent
            failure FAILURE_RESPONSES
            tags WORK_ITEMS_TAGS
          end
          params do
            use :label_event_params
          end
          route_setting :lifecycle, :beta
          route_setting :authorization,
            permissions: :read_work_item,
            boundary_type: :group,
            boundary_param: :id
          get ':work_item_iid/resource_label_events/:event_id' do
            render_label_event_for(work_item_for!(find_group!(params[:id]), params[:work_item_iid]), params[:event_id])
          end
        end
      end
    end
  end
end
