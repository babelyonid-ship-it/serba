# frozen_string_literal: true

module EE
  module API
    module Mcp
      module Handlers
        module CallTool
          extend ActiveSupport::Concern
          extend ::Gitlab::Utils::Override

          class SessionRefusedError < ::API::Mcp::Handlers::CallTool::ToolDeniedError
            def message
              format("Tool '%{tool_name}' is refused because its Duo session's workflow can't be resolved",
                tool_name: tool_name)
            end

            def result_text
              "#{tool_name} is refused because its Duo session's workflow can't be resolved."
            end
          end

          private

          override :failed_result
          def failed_result(result)
            return super unless result.is_a?(::Analytics::Orbit::CommandInterceptor::OrbitQuery)

            reason = result.response.error_reason
            ::Mcp::Tools::Base::Response.error('Orbit query failed', reason: reason) if reason
          end

          override :discard_result
          def discard_result(result)
            return super unless result.is_a?(::Analytics::Orbit::CommandInterceptor::OrbitQuery)

            body = result.response.body
            body.close if body.respond_to?(:close)
          end

          override :check_tool_governance!
          def check_tool_governance!(tool, tool_name, current_user, params)
            return tool.governed_lookups.clear unless ::Ai::ToolRules::McpGovernance.enabled_anywhere?

            result = ::Ai::ToolRules::McpGovernance.check_denied(
              containers: tool_governed_containers(tool, params).containers,
              tool_name: canonical_tool_name(tool_name),
              current_user: current_user,
              access_token: context&.access_token
            )
            return tool.governed_lookups.clear unless result

            if result[:denied]
              raise SessionRefusedError, tool_name if result[:refused]

              raise ::API::Mcp::Handlers::CallTool::ToolDeniedError.new(tool_name, result[:denied_by])
            end

            tool.governed_lookups.clear unless ::Feature.enabled?(:mcp_reuse_governed_lookups, current_user)
          end

          def container_readable?(container, current_user)
            ::Ai::ToolRules::McpGovernance.container_readable?(container, current_user)
          end

          def canonical_tool_name(tool_name)
            manager.resolve_alias(tool_name)
          end

          override :search_fields
          def search_fields(tool_name, params)
            arguments = arguments_as_sent(params)
            return super unless canonical_tool_name(tool_name) == 'search' && arguments.respond_to?(:key?)

            fields = {
              has_group_id: arguments[:group_id].present?.to_s,
              has_project_id: arguments[:project_id].present?.to_s
            }
            scope = arguments[:scope]
            return fields if scope.blank?

            fields[:scope] = ::Search::Scopes.all_scope_names.include?(scope.to_s) ? scope.to_s : 'other'
            fields
          end

          # rubocop:disable Metrics/ParameterLists -- mirrors the CE signature it overrides
          override :track_finish_event
          def track_finish_event(
            tool_name, request_id, current_user, success:, tool: nil, error: nil, params: nil,
            duration_s: nil, dispatch: nil
          )
            # rubocop:enable Metrics/ParameterLists
            super

            failure_reason = error && audit_failure_reason(error)

            # Every call is an invocation, so a blocked one still counts in "tools invoked".
            # A failure adds a second event.
            capture_audit_events(
              success ? %i[tool_invoked] : %i[tool_invoked tool_failed],
              tool_name, current_user, tool: tool, params: params, error: error, duration_s: duration_s,
              dispatched_tool_name: dispatch&.dig(:tool_name), failure_reason: failure_reason
            )
          end

          # @note The unauthorized/not_found split is for telemetry only: audit events are readable by
          #   group owners, so a hidden project must not be distinguishable from a missing one there.
          def audit_failure_reason(error)
            return 'not_found' if error.try(:unreadable_project)

            tool_status(error)
          end

          def capture_audit_events(kinds, tool_name, current_user, tool:, params:, **details)
            ::Mcp::Audit::CaptureToolCallService.new(
              current_user: current_user,
              scope: tracking_scope(tool, params, current_user),
              kinds: kinds,
              tool_name: tool_name,
              arguments: arguments_as_sent(params),
              **details
            ).execute
          rescue StandardError => e
            ::Gitlab::ErrorTracking.track_exception(e, mcp_tool: tool_name)
          end

          override :tool_call_namespace
          def tool_call_namespace(tool, params, current_user)
            scope = tracking_scope(tool, params, current_user)
            (scope[:project] || scope[:namespace])&.root_ancestor
          end

          override :tracking_scope
          def tracking_scope(tool, params, current_user)
            strong_memoize(:tracking_scope) do
              containers = tracking_containers(tool, params, current_user)

              {
                project: containers.find { |container| container.is_a?(::Project) },
                namespace: containers.find { |container| container.is_a?(::Group) }
              }.compact
            end
          end

          def tracking_containers(tool, params, current_user)
            return [] unless tool

            containers = tool.declared_containers(arguments_as_sent(params)).containers

            # Attribution reaches logs and usage events, so a container the caller cannot read is dropped.
            containers.select { |container| container_readable?(container, current_user) }
          rescue ArgumentError
            []
          rescue StandardError => e
            ::Gitlab::ErrorTracking.track_exception(e, mcp_tool: params[:name])
            []
          end
        end
      end
    end
  end
end
