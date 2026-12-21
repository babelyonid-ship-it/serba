# frozen_string_literal: true

module API
  module Entities
    module WorkItems
      module Features
        class AgentPlan < Grape::Entity
          expose :ai_planning_enabled?,
            as: :ai_planning_enabled,
            documentation: {
              type: 'Boolean', example: true,
              desc: 'Whether planning is turned on for the work item. Becomes `true` when planning is turned on, ' \
                'or when workplan content or a readiness score is saved. Stays `true` unless the work item ' \
                'changes to a type without a workplan.'
            }

          expose :has_content?,
            as: :has_content,
            documentation: {
              type: 'Boolean', example: true,
              desc: 'Whether the workplan has content. False if no workplan was written or the workplan ' \
                'was cleared, even when `ai_planning_enabled` is `true`.'
            }

          expose :readiness_score,
            documentation: {
              type: 'Integer', example: 85,
              desc: 'Readiness score of the workplan, from 0 to 100. ' \
                'Requires the `workplan` feature flag for the root namespace.'
            },
            expose_nil: true
        end
      end
    end
  end
end
