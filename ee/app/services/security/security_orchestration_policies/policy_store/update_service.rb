# frozen_string_literal: true

module Security
  module SecurityOrchestrationPolicies
    module PolicyStore
      class UpdateService < BaseService
        # A change to any other attribute schedules a drift check.
        DRIFT_CHECK_IGNORED_ATTRIBUTES = %i[name description].freeze

        def initialize(container:, current_user:, policy_id:, params:)
          super(container: container, current_user: current_user, params: params)

          @policy_id = policy_id
        end

        def execute
          return forbidden_error unless authorized_to_write?(:update_govern_policy)
          return experiment_not_active_error unless experiment_active?
          return conflicting_scope_error if conflicting_scope?

          existing_policy = find_writable_policy(policy_id)
          return policy_not_found_error unless existing_policy

          # An update may omit trigger_type, so the stored trigger is checked too.
          trigger_types = [params[:trigger_type], existing_policy.trigger_type]
          return tool_call_trigger_disabled_error if trigger_types.any? { |type| tool_call_trigger_disabled?(type) }

          added_rule_type = unevaluated_rule_type(except: existing_policy.rules.filter_map { |rule| rule['type'] })
          return unevaluated_rule_error(added_rule_type) if added_rule_type

          result = ::Gitlab::PolicyStore.update(policy_id, params, readable_namespace_ids)
          if settings_drift_check_attributes_changed?(result.changed_attribute_names)
            schedule_settings_drift_check(result.policy)
          end

          ServiceResponse.success(payload: { policy: result.policy })
        rescue ::Gitlab::PolicyStore::NotFound
          policy_not_found_error
        rescue ::Gitlab::PolicyStore::EngineError => error
          engine_error(error, policy_id: policy_id)
        rescue ::Gitlab::PolicyStore::ValidationError => error
          ServiceResponse.error(message: error.message, reason: :invalid)
        end

        private

        attr_reader :policy_id

        def settings_drift_check_attributes_changed?(changed)
          (changed - DRIFT_CHECK_IGNORED_ATTRIBUTES).any?
        end
      end
    end
  end
end
