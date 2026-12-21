# frozen_string_literal: true

module API
  module Helpers
    module WorkItems
      module Update
        TYPE_CHANGE_CONFLICTING_PARAMS = %i[title confidential state_event features].freeze

        def execute_work_item_update(work_item)
          check_work_item_rest_api_feature_flag!
          authorize! :update_work_item, work_item
          validate_requested_keys!(available_features: declared_features)

          return execute_work_item_type_change(work_item) if work_item_type_change_requested?

          validator = ::Gitlab::Auth::ScopeValidator.new(current_user, Gitlab::Auth::RequestAuthenticator.new(request))
          update_params = build_update_work_item_params.merge(scope_validator: validator)
          feature_params = extract_update_feature_params(work_item)
          validate_supported_features!(work_item.work_item_type, work_item.resource_parent, feature_params)

          ::WorkItems::UpdateService.new(
            container: work_item.resource_parent,
            current_user: current_user,
            params: update_params,
            widget_params: feature_params
          ).execute(work_item)
        rescue QuickActions::InterpretService::QuickActionsNotAllowedError => e
          forbidden!(e.message)
        end

        def render_work_item_update(result)
          # `subscription_event` can flip the subscription in the same request, so the renderer needs the reloaded rows.
          # Skipped on failure: render_work_item_response calls render_api_error! there, which discards the preload.
          feature_keys = requested_feature_keys(params[:features]&.keys&.join(','))
          work_item = result[:work_item]
          subscriptions =
            if result[:status] == :success && work_item
              preload_notifications_subscriptions([work_item], feature_keys)
            else
              {}
            end

          render_work_item_response(result, status: 200, notifications_subscriptions: subscriptions)
        end

        private

        def work_item_type_change_requested?
          params.key?(:work_item_type_name) || params.key?(:work_item_type_id)
        end

        def execute_work_item_type_change(work_item)
          forbidden!('Changing the work item type requires the api scope') unless api_scope_token?

          conflicting_params = TYPE_CHANGE_CONFLICTING_PARAMS.select { |key| params.key?(key) }
          if conflicting_params.any?
            bad_request!(
              "work_item_type_name and work_item_type_id cannot be used with #{conflicting_params.join(', ')}"
            )
          end

          work_item_type = find_work_item_type!(
            work_item.namespace, name: params[:work_item_type_name], id: params[:work_item_type_id]
          )

          result = ::WorkItems::ConvertService.new(
            work_item, current_user: current_user, work_item_type: work_item_type
          ).execute
          render_api_error!(result.message, :forbidden) if result.reason == :forbidden

          result
        end

        # @note Same scope rule as GraphQL workItemConvert, which does not allow ai_workflows tokens.
        def api_scope_token?
          ::Gitlab::Auth::ScopeValidator.new(current_user, Gitlab::Auth::RequestAuthenticator.new(request))
            .valid_for?([:api])
        end

        def build_update_work_item_params
          update_params = {}
          update_params[:title] = params[:title] if params.key?(:title)
          update_params[:confidential] = params[:confidential] if params.key?(:confidential)
          update_params[:state_event] = params[:state_event] if params.key?(:state_event)
          update_params[:lock_version] = params[:lock_version] if params.key?(:lock_version)
          update_params
        end

        def extract_update_feature_params(work_item)
          return {} unless params.key?(:features)

          feature_input = declared_params(include_missing: false)[:features].to_h.deep_symbolize_keys

          feature_params = feature_input.each_with_object({}) do |(key, value), hash|
            service_key = :"#{key}_widget"

            case key
            when :hierarchy
              if value.key?(:parent_id)
                parent_id = value.delete(:parent_id)
                if parent_id.nil?
                  value[:parent] = nil
                else
                  parent = ::WorkItem.find_by_id(parent_id)
                  not_found!("Parent work item #{parent_id}") if parent.nil?
                  value[:parent] = parent
                end
              end
            when :award_emoji
              value[:action] = value[:action].to_sym if value[:action]
            end

            hash[service_key] = value
          end

          strip_disabled_feature_params!(feature_params, work_item.work_item_type, work_item.resource_parent)
          feature_params
        end
      end
    end
  end
end

API::Helpers::WorkItems::Update.prepend_mod
