# frozen_string_literal: true

module Ai
  module Catalog
    module ItemConsumers
      class UpdateService
        include EventsTracking
        include Gitlab::Utils::StrongMemoize

        def initialize(item_consumer, current_user, params)
          @current_user = current_user
          @item_consumer = item_consumer
          @params = params.slice(:pinned_version_prefix, :variables_attributes)
        end

        def execute
          return error_no_permissions unless allowed?
          return variables_error if variables_error
          return validation_error if validation_error&.error?

          reset_to_latest_version_for_owner_project

          preparation = prepare_software_factory
          return preparation if preparation.error?

          updated, variable_auditor = update_item_consumer

          if updated
            track_item_consumer_event(item_consumer, 'update_ai_catalog_item_consumer', item_consumer.flow_triggers)
            send_audit_events(item_consumer, audit_event_name)
            variable_auditor&.audit
            reconcile_software_factory
            ServiceResponse.success(payload: { item_consumer: item_consumer, warnings: preparation.payload[:warnings] })
          else
            error_updating
          end
        end

        private

        attr_reader :current_user, :item_consumer, :params

        def update_item_consumer
          return [item_consumer.update(params), nil] unless params.key?(:variables_attributes)

          variable_auditor = nil
          updated = item_consumer.transaction do
            item_consumer.lock!('FOR NO KEY UPDATE')
            variable_auditor = VariableAuditor.new(item_consumer, current_user, params[:variables_attributes])
            item_consumer.update(params) || raise(ActiveRecord::Rollback)
          end || false

          [updated, variable_auditor]
        rescue ActiveRecord::RecordNotFound => e
          raise unless e.model == ::Ai::Catalog::ItemConsumerVariable.name

          item_consumer.errors.add(:base, 'Variable not found')
          [false, nil]
        rescue ActiveRecord::RecordNotUnique => e
          raise unless e.message.include?('index_ai_catalog_item_consumer_variables_on_consumer_id_and_key')

          item_consumer.errors.add(:variables, s_('AICatalog|key is already used by a variable of this flow'))
          [false, nil]
        end

        def allowed?
          Ability.allowed?(current_user, :admin_ai_catalog_item_consumer, item_consumer)
        end

        def error_no_permissions
          error("You don't have permission to update this configuration")
        end

        def software_factory_project_consumer?
          item_consumer.software_factory? && item_consumer.project_id.present?
        end

        def prepare_software_factory
          return ServiceResponse.success(payload: { warnings: [] }) unless software_factory_project_consumer?

          result = ::Ai::DapFactory::PrepareService.new(
            project: item_consumer.project, current_user: current_user, version: target_version
          ).turn_on_flows
          result.error? ? error(result.message) : result
        end

        def target_version
          prefix = params.fetch(:pinned_version_prefix, item_consumer.pinned_version_prefix)
          item_consumer.item.resolve_version(prefix, track_missing: false)
        end

        def reconcile_software_factory
          return unless software_factory_project_consumer?

          ::Ai::DapFactory::ReconcileWorker.perform_async(item_consumer.id, current_user.id)
        end

        def variables_error
          return unless params.key?(:variables_attributes)
          return error_variables_disabled unless variables_enabled?
          return error_variables_unavailable unless variables_available?
          return error_group_configuration if item_consumer.project_id.nil?
          return error_hosted_runner_only if hosted_runner_only?
          return error_no_variable_permissions unless variables_allowed?

          error_duplicate_variable_ids if duplicate_variable_ids?
        end
        strong_memoize_attr :variables_error

        def variables_enabled?
          ::Feature.enabled?(:ai_catalog_flow_variables, item_consumer.container)
        end

        def error_variables_disabled
          error('Flow variables are not available')
        end

        def variables_available?
          item_consumer.item.flow?
        end

        def error_variables_unavailable
          error('Variables can only be set on a flow')
        end

        def error_group_configuration
          error('Variables can only be set on a flow enabled in a project')
        end

        def hosted_runner_only?
          !!item_consumer.item.foundational_flow&.gitlab_hosted_runner_only
        end

        def error_hosted_runner_only
          error('Variables cannot be set on a flow that runs only on GitLab-hosted runners')
        end

        # @note admin_ai_catalog_item_consumer is also a custom ability, so variable writes need their own permission.
        def variables_allowed?
          Ability.allowed?(current_user, :update_ai_catalog_item_consumer_variable, item_consumer)
        end

        def error_no_variable_permissions
          error("You don't have permission to update the variables of this flow")
        end

        def duplicate_variable_ids?
          ids = Array(params[:variables_attributes]).filter_map { |attrs| attrs.to_h.stringify_keys['id']&.to_i }
          ids.uniq.size != ids.size
        end

        def error_duplicate_variable_ids
          error('Variables cannot list the same variable more than once')
        end

        def audit_event_name
          "update_enabled_ai_catalog_#{item_consumer.item.item_type}"
        end

        # TODO refactor these validations into the `ItemConsumer` model
        # https://gitlab.com/gitlab-org/gitlab/-/issues/581655
        def validation_error
          return unless params.key?(:pinned_version_prefix)

          if params[:pinned_version_prefix].nil?
            return if nil_version_pin_enforced?

            return error_pinned_version_prefix_nil
          end

          error_version_is_not_released if resolved_version.nil? || !resolved_version.released?
        end
        strong_memoize_attr :validation_error

        def error_pinned_version_prefix_nil
          error('pinned_version_prefix must be present')
        end

        def error_version_is_not_released
          error('pinned_version_prefix must resolve to a released version of the agent or flow')
        end

        def error(message)
          ServiceResponse.error(payload: { item_consumer: item_consumer }, message: Array(message))
        end

        def error_updating
          error(item_consumer.errors.full_messages.presence || 'Failed to update this configuration')
        end

        def resolved_version
          @resolved_version ||= item_consumer.item.resolve_version(params[:pinned_version_prefix], track_missing: false)
        end

        def nil_version_pin_enforced?
          item_consumer.project_id.present? && item_consumer.project_id == item_consumer.item.project_id
        end
        strong_memoize_attr :nil_version_pin_enforced?

        def reset_to_latest_version_for_owner_project
          return unless nil_version_pin_enforced?

          # nil defaults to the latest version
          params[:pinned_version_prefix] = nil
        end
      end
    end
  end
end
