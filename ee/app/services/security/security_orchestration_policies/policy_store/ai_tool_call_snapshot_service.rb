# frozen_string_literal: true

module Security
  module SecurityOrchestrationPolicies
    module PolicyStore
      # Compiles the AI tool-call policies ToolCallGate enforces on a project into the patterns a
      # coding agent harness matches locally, without a policy engine.
      class AiToolCallSnapshotService < BaseService
        SCHEMA_VERSION = 2
        TRIGGER = ::Gitlab::PolicyStore::Triggers::AI_AGENT_TOOL_CALL_REQUESTED
        ENFORCE = 'enforce'
        BLOCK = ::Gitlab::PolicyStore::Actions::BLOCK
        ASK_USER = ::Gitlab::PolicyStore::Actions::ASK_USER
        NOT_APPLICABLE = 'not_applicable'

        def initialize(project:, current_user:)
          super(container: project, current_user: current_user)
        end

        # @note PolicySet is the set ToolCallGate evaluates, so the snapshot enforces the same
        #   policies. The exception is an organization shared across tenants, as on GitLab.com:
        #   its organization-wide policies stay hidden from tenants, as in ListService, and only
        #   ToolCallGate enforces them.
        def execute
          return forbidden_error unless authorized?(:read_govern_policy)
          return ServiceResponse.success(payload: snapshot_for([])) unless tool_call_policies_enabled?

          policies = ::Govern::PolicyEngine::PolicySet.for(project: container, trigger: TRIGGER)
          policies = policies.reject { |policy| policy[:namespace_id].nil? } if organization_shared_across_tenants?

          ServiceResponse.success(payload: snapshot_for(policies))
        rescue ::Govern::PolicyEngine::PolicySet::TooManyPolicies
          too_many_policies_error
        rescue ::Govern::PolicyEngine::PolicySet::InvalidPolicy, ::Gitlab::PolicyStore::Error => error
          engine_error(error, project_id: container.id)
        end

        private

        # @note While this is off, GitLab evaluates no tool call, so the snapshot is empty and a harness
        #   stops blocking too. A 404 would not do that, because a harness keeps its saved snapshot.
        def tool_call_policies_enabled?
          ::Feature.enabled?(:ai_agent_tool_call_policies, container.root_ancestor)
        end

        def snapshot_for(policies)
          skipped_rules = []
          deciding_actions = policies.to_h { |policy| [policy[:id], deciding_action_for(policy)] }.compact
          deciding_policies = policies.select { |policy| deciding_actions.key?(policy[:id]) }

          compiled_policies = applicable(deciding_policies).filter_map do |policy|
            compiled_policy_for(policy, deciding_actions[policy[:id]], skipped_rules)
          end

          {
            schema_version: SCHEMA_VERSION,
            generated_at: Time.current.utc.iso8601,
            project: { id: container.id, full_path: container.full_path },
            policies: compiled_policies,
            skipped_rules: skipped_rules
          }
        end

        def compiled_policy_for(policy, action, skipped_rules)
          rules = compiled_rules_for(policy, skipped_rules)
          return if rules.empty?

          {
            id: policy[:id],
            version: policy[:version],
            name: policy[:name],
            mode: policy[:mode],
            action: action['type'],
            message: message_for(policy, action),
            rules: rules
          }
        end

        # @note A rule the harness cannot match, such as a custom Rego rule, is reported rather than
        #   dropped silently, so the gap between what the server and the harness enforce stays visible.
        def compiled_rules_for(policy, skipped_rules)
          policy[:rules].each_with_index.filter_map do |authored_rule, rule_index|
            rule = ::Gitlab::PolicyStore::JsonValue.deep_stringify(authored_rule)

            if rule['type'] == ::Gitlab::PolicyStore::Rules::AI_TOOL_CALL_CONTROL
              compiled_rule_for(rule['value'], rule_index)
            else
              skipped_rules << { policy_id: policy[:id], rule_index: rule_index, type: rule['type'] }
              nil
            end
          end
        end

        def compiled_rule_for(value, rule_index)
          fields = ::Gitlab::PolicyStore::RuleTranspiler::Emitters::AiToolCallControl.matched_fields(value)

          { rule_index: rule_index, target: value['target'], **fields.transform_keys(&:to_sym) }
        end

        # @note As in ToolCallGate, only an enforce-mode policy decides a tool call, and a block wins
        #   over an ask.
        def deciding_action_for(policy)
          return unless policy[:mode] == ENFORCE

          actions = ::Gitlab::PolicyStore::JsonValue.deep_stringify(policy[:actions].to_a)

          actions.find { |action| action['type'] == BLOCK } || actions.find { |action| action['type'] == ASK_USER }
        end

        # @note Resolved here, so the harness shows the gate's own wording without carrying translations.
        def message_for(policy, action)
          action.dig('value', 'message').presence ||
            ::Govern::PolicyEngine::ToolCallGate.fallback_message(fallback_decision_for(action), policy[:name])
        end

        def fallback_decision_for(action)
          if action['type'] == ASK_USER
            ::Govern::PolicyEngine::ToolCallGate::ASK
          else
            ::Govern::PolicyEngine::ToolCallGate::DENY
          end
        end

        # @note Only a scope the engine rules out drops a policy. For a blocklist, keeping a policy whose
        #   scope cannot be evaluated, or might apply, is the fail-closed choice. Scope is evaluated
        #   against the document ToolCallGate builds, less the tool call, so both read the same values.
        def applicable(policies)
          return policies if policies.empty?

          not_applicable_ids = not_applicable_policy_ids(policies)
          policies.reject { |policy| not_applicable_ids.include?(policy[:id]) }
        end

        def not_applicable_policy_ids(policies)
          response = ::Govern::PolicyEngine::GlazEngine.new(container.organization).list_policies(
            trigger: TRIGGER,
            context: ::Govern::PolicyEngine::ToolCallContext.build_without_tool_call(
              project: container, trigger: TRIGGER, actor: current_user
            ),
            policies: policies
          )

          response[:policies].filter_map { |row| row[:policy_id] if row[:applicability] == NOT_APPLICABLE }
        rescue ArgumentError, RuntimeError => error
          ::Gitlab::ErrorTracking.track_exception(error, project_id: container.id, trigger: TRIGGER)

          []
        end

        def too_many_policies_error
          ServiceResponse.error(
            message: s_('GovernPolicies|Too many AI tool-call policies apply to this project to compile a snapshot'),
            reason: :unprocessable
          )
        end
      end
    end
  end
end
