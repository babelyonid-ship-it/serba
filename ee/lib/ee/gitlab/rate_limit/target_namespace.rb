# frozen_string_literal: true

module EE
  module Gitlab
    module RateLimit
      module TargetNamespace
        extend ::Gitlab::Utils::Override

        override :plan_for
        def plan_for(root_namespace_id)
          ::Gitlab::RateLimit::TierResolver.namespace_tier_for(root_namespace_id)
        end
      end
    end
  end
end
