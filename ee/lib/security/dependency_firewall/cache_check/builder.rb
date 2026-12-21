# frozen_string_literal: true

module Security
  module DependencyFirewall
    module CacheCheck
      # Builds the before_script that checks the packages restored from the CI cache. Its own flags only:
      # the job proxy and native enablement flags do not affect it.
      class Builder < JobInjection::Builder
        SCRIPT = Script.script.freeze

        private

        # @note dependency_firewall_cache_evaluation is read for the root ancestor, as the evaluate_cache
        #   endpoint reads it, so the check is never injected where the endpoint answers 404.
        def enabled?
          ::Feature.enabled?(:dependency_firewall_cache_check_injection, project) &&
            ::Feature.enabled?(:dependency_firewall_cache_evaluation, project.root_ancestor)
        end

        # @note Not while monitoring, where nothing may block a job.
        def build_scripts
          { before_script: [SCRIPT] } if enforced?
        end
      end
    end
  end
end
