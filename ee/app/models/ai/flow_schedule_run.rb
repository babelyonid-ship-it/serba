# frozen_string_literal: true

module Ai
  class FlowScheduleRun < ApplicationRecord
    self.table_name = :ai_flow_schedule_runs

    belongs_to :project, optional: false
    belongs_to :flow_trigger, class_name: 'Ai::FlowTrigger',
      foreign_key: :ai_flow_trigger_id, inverse_of: false, optional: false

    enum :reason, {
      project_archived: 0,
      project_pending_deletion: 1,
      usage_quota_exceeded: 2,
      beta_features_unavailable: 3,
      scheduled_automations_disabled: 4,
      flow_execution_disabled: 5
    }

    populate_sharding_key :project_id, source: :flow_trigger

    validates :reason, presence: true

    validate :flow_trigger_project_matches, if: :flow_trigger

    private

    def flow_trigger_project_matches
      return if flow_trigger.project_id == project_id

      errors.add(:base, 'flow_trigger project does not match project')
    end
  end
end
