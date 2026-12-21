# frozen_string_literal: true

module Ai
  module Catalog
    class FoundationalFlow
      module SecurityReview
        # Fields of agent_platform_security_review_context
        # (schema: json_schemas/agent_platform/agent_platform_security_review_context): the per-project
        # settings of Security Review Flow, read from CI/CD variables.
        #
        # Built at workflow start, so every start path (trigger, mention, API) carries the setting.
        module Context
          module_function

          HOLD_BACK_TIER_3_VARIABLE = 'SECURITY_REVIEW_HOLD_BACK_TIER_3'

          # @note Returns nil, so no envelope is sent, unless the setting is on. Only `*`-scoped variables
          #   are read, as a workflow has no environment when it starts. Protected variables count.
          def call(runtime_context:)
            project = runtime_context.project
            return unless project
            return unless variable_value(project).to_s.strip.casecmp?('true')

            { 'hold_back_tier_3' => 'true' }
          end

          # @note A project variable overrides the variable of its groups, nearest group first.
          def variable_value(project)
            project_value(project) || group_value(project.group)
          end

          def project_value(project)
            project.variables.env_var.by_environment_scope('*').by_key(HOLD_BACK_TIER_3_VARIABLE)
              .first&.value
          end

          def group_value(group)
            return unless group

            ::Gitlab::Ci::Variables::Builder::Group.new(group)
              .secret_variables(environment: nil, protected_ref: true, only: HOLD_BACK_TIER_3_VARIABLE)
              .to_a.reject(&:file?).last&.value
          end
        end
      end
    end
  end
end
