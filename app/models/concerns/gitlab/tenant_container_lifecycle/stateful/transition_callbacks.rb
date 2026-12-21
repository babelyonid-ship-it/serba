# frozen_string_literal: true

module Gitlab
  module TenantContainerLifecycle
    module Stateful
      # Shared state machine callbacks.
      # Used by Namespaces::Stateful and Organizations::Stateful.
      #
      # Including classes must implement `stateful_detail` (private) to return
      # the associated detail model (e.g. namespace_details or organization_detail).
      # Note: Organizations::Stateful defines its own soft-deletion callbacks
      # (set_soft_deletion_data, clear_soft_deletion_data) instead of using
      # set_deletion_schedule_data and clear_deletion_schedule_data from this module.
      module TransitionCallbacks
        private

        def update_state_metadata(transition, error: nil)
          stateful_detail.last_error = error
          stateful_detail.last_changed_by_user_id = transition_user(transition)&.id
          write_state_metadata_timestamp(:last_updated_at)
        end

        def set_deletion_schedule_data(transition)
          self.deletion_scheduled_at = Time.current
          stateful_detail.deletion_scheduled_by_user_id = transition_user(transition).id
        end

        def clear_deletion_schedule_data(_transition)
          self.deletion_scheduled_at = nil
          remove_state_metadata_keys('deletion_scheduled_by_user_id')
        end

        # @note The typed :datetime setter writes "%F %R:%S.%L", which fails the schema's ISO8601
        #   `date-time` format. Assign through the jsonb setter to store ISO8601 and mark it dirty.
        def write_state_metadata_timestamp(key)
          stateful_detail.state_metadata = stateful_detail.state_metadata.merge(key.to_s => Time.current.as_json)
        end

        # @note Assign through the jsonb setter so the typed accessors are reset along with the hash.
        def remove_state_metadata_keys(*keys)
          stateful_detail.state_metadata = stateful_detail.state_metadata.except(*keys)
        end

        def update_state_metadata_on_failure(transition)
          error_message = build_transition_error_message(transition)
          update_state_metadata(transition, error: error_message)
          stateful_detail.save!
        end

        def build_transition_error_message(transition)
          base_message =
            "Cannot transition from #{transition.from_name} to #{transition.to_name} via #{transition.event}"

          reasons = []
          reasons << errors[:state].join(', ') if errors[:state].present?

          reasons.any? ? "#{base_message}: #{reasons.join('; ')}" : "#{base_message}: unknown reason"
        end

        def stateful_detail
          raise NotImplementedError, "#{self.class}#stateful_detail must be implemented"
        end
      end
    end
  end
end
