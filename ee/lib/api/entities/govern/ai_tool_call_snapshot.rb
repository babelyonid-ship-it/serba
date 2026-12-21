# frozen_string_literal: true

module API
  module Entities
    module Govern
      class AiToolCallSnapshot < Grape::Entity
        expose :schema_version, documentation: { type: 'Integer', example: 2 }
        expose :generated_at, documentation: { type: 'String', example: '2026-11-11T05:01:06Z' }
        expose :project, documentation: { type: 'Hash', example: { id: 2, full_path: 'gitlab-org/gitlab-test' } }
        expose :policies, documentation: {
          type: 'Hash', is_array: true,
          example: [{ id: 1, version: 1, name: 'No publishing', mode: 'enforce', action: 'block', message: 'Use CI/CD',
                      rules: [{ rule_index: 0, target: 'command', blocked_patterns: ['npm\\s+publish'] }] }]
        }
        expose :skipped_rules, documentation: {
          type: 'Hash', is_array: true, example: [{ policy_id: 1, rule_index: 1, type: 'custom' }]
        }
      end
    end
  end
end
