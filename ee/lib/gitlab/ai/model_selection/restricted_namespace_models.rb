# frozen_string_literal: true

module Gitlab
  module Ai
    module ModelSelection
      # Namespace-level eligibility for models that need their own per-customer
      # gate, independent of whichever flag unlocks the surrounding feature (e.g.
      # bl_security_analyzer for BLSA). Each gated model has its own flag,
      # actor-scoped per top-level group via the same Flipper mechanism used
      # elsewhere in GitLab.
      module RestrictedNamespaceModels
        MYTHOS_MODEL_REFS = %w[claude_mythos_5_1 claude_mythos_5_2].freeze

        # @param namespace [Namespace] a group or subgroup
        # @return [Boolean] whether the top-level group has Mythos access
        def self.mythos_enabled_for?(namespace)
          ::Feature.enabled?(:mythos_restricted_namespace_model, namespace.root_ancestor)
        end

        def self.namespace_eligible?(namespace, model_ref)
          return true unless namespace

          case model_ref
          when *MYTHOS_MODEL_REFS
            mythos_enabled_for?(namespace)
          else
            true
          end
        end

        # @note Self-Managed cannot use the Mythos models on any feature, so only SaaS and Dedicated offer them.
        def self.instance_eligible?(model_ref)
          return true unless MYTHOS_MODEL_REFS.include?(model_ref.to_s)

          ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions) ||
            ::Gitlab::Dedicated.feature_available?(:restricted_flow_proof_tokens)
        end
      end
    end
  end
end
