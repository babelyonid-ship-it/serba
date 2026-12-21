# frozen_string_literal: true

module Mcp
  module Tools
    module Concerns
      module ObservabilityInstanceAccess
        extend ActiveSupport::Concern
        include ::Gitlab::Utils::StrongMemoize
        include ::Mcp::Tools::Concerns::UrlParser

        PARENT_PARAMS = %i[url project_id group_id].freeze
        RATE_LIMIT_KEY = :observability_mcp_query
        SOURCE_TYPE = 'mcp'
        MAX_VALUE_LENGTH = 256

        PARENT_SCHEMA_PROPERTIES = {
          url: {
            type: 'string',
            description: 'GitLab URL of the project or group.'
          },
          project_id: {
            type: 'string',
            description: 'ID or full path of the project, for example gitlab-org/gitlab. Results cover the ' \
              'nearest group with Observability set up, not only this project, and tool rules for that group apply.'
          },
          group_id: {
            type: 'string',
            description: 'ID or full path of the group, for example gitlab-org.'
          }
        }.freeze

        def available?(current_user)
          current_user.present? && tools_enabled_for?(current_user)
        end

        def governed_containers(arguments)
          tool_governed_containers(arguments) do |args|
            next [] unless tools_enabled_for?(current_user)

            resource = resource_from(args || {})
            setting_group = ::Observability::GroupO11ySetting.observability_setting_for(resource)&.group
            readable = setting_group && Ability.allowed?(current_user, auth_ability, setting_group)
            [resource, (setting_group if readable)].uniq
          end
        end

        protected

        def auth_ability
          :read_observability_portal
        end

        def granular_permissions
          [:read_observability_portal]
        end

        def observability_group
          return unless tools_enabled_for?(current_user)

          group = observability_setting&.group
          unless group.is_a?(::Group) && observability_setting.o11y_service_url.present?
            # Don't reveal whether Observability is set up to users who can't read it.
            access_resource = observability_resource.is_a?(::Project) ? observability_resource.group : nil
            return unless Ability.allowed?(current_user, auth_ability, access_resource || observability_resource)

            raise ::Mcp::Tools::Concerns::ResourceFinder::ResourceNotFoundError, not_set_up_message(group)
          end

          return unless ::Feature.enabled?(:observability_sass_features, group)

          group
        end

        def with_instance_client
          return rate_limited_error if rate_limited?

          yield ::Observability::O11yInstanceClient.new(
            o11y_settings: observability_setting,
            user: current_user,
            source_type: SOURCE_TYPE
          )
        rescue ::Observability::O11yInstanceClient::ResponseError => e
          ::Mcp::Tools::Base::Response.error("Observability request failed: #{truncate(e.message)}",
            reason: ::Mcp::Tools::Base::Response.reason_for_http_status(e.status))
        rescue ::Observability::O11yInstanceClient::Error => e
          ::Mcp::Tools::Base::Response.error(e.message, reason: ::Mcp::Tools::Base::Response::Reason::ERROR)
        end

        def success_response(data, metadata = {})
          data = data.merge(metadata: { group: observability_setting.group.full_path }.merge(metadata))
          formatted_content = [{ type: ::Mcp::Tools::Base::Response::TEXT_CONTENT, text: Gitlab::Json.generate(data) }]
          ::Mcp::Tools::Base::Response.success(formatted_content, data)
        end

        private

        def tools_enabled_for?(user)
          ::Feature.enabled?(:mcp_observability_tools, user)
        end

        def not_set_up_message(namespace)
          if namespace.is_a?(::Namespaces::UserNamespace)
            'Observability tools do not support personal namespaces yet'
          else
            'Observability is not set up for this project or group'
          end
        end

        def truncate(value)
          value.to_s.truncate(MAX_VALUE_LENGTH)
        end

        def format_value(value)
          case value
          when Numeric, true, false, nil then value
          else truncate(value)
          end
        end

        def observability_setting
          ::Observability::GroupO11ySetting.observability_setting_for(observability_resource)
        end
        strong_memoize_attr :observability_setting

        def observability_resource
          resource_from(arguments)
        end
        strong_memoize_attr :observability_resource

        def resource_from(args)
          provided = PARENT_PARAMS.select { |key| args[key].present? }

          raise ArgumentError, 'Provide exactly one of: url, project_id, or group_id' unless provided.one?

          case provided.first
          when :project_id then find_project!(args[:project_id].to_s)
          when :group_id then find_group!(args[:group_id].to_s)
          else resolve_parent_from_url(args[:url])[:record]
          end
        end

        def rate_limited?
          limiter = ::Gitlab::ApplicationRateLimiter
          scope = { user: current_user }

          return limiter.throttled?(RATE_LIMIT_KEY, scope: scope) unless request

          limiter.throttled_request?(request, current_user, RATE_LIMIT_KEY, scope: scope)
        end

        def rate_limited_error
          ::Mcp::Tools::Base::Response.rate_limited_error(
            ::Gitlab::ApplicationRateLimiter.throttled_error_message,
            retry_after: ::Gitlab::ApplicationRateLimiter.period_for(RATE_LIMIT_KEY),
            limit: RATE_LIMIT_KEY
          )
        end
      end
    end
  end
end
