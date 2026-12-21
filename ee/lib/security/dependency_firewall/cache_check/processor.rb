# frozen_string_literal: true

module Security
  module DependencyFirewall
    module CacheCheck
      # Prepends the cache check to the before_script of each script job that restores a cache.
      class Processor < JobInjection::Processor
        VARIABLE_REFERENCE = /\A\$(?:([A-Za-z_][A-Za-z0-9_]*)|\{([A-Za-z_][A-Za-z0-9_]*)\})\z/

        private

        # @note A job without a cache can still have `node_modules` from the artifacts of an earlier job, which
        #   the runner downloads before the job script runs. The check reads only what a cache restored.
        def wrappable?(name, job)
          super && !policy_variables(job).nil?
        end

        # @note Runner expands the variables of a `policy` when the job runs, so the check gets their names and
        #   decides in the job's shell (see `_dfw_c_restores_cache`). The assignment is always written, empty when
        #   no variable is needed, so a CI variable of that name cannot skip the check.
        def before_script_for(job)
          ["_dfw_c_policy_vars='#{policy_variables(job).join(' ')}'", *before_script]
        end

        # @note Nil when no cache of the job can restore, and an empty list when one restores whatever the
        #   variables are. Otherwise the names of the variables that hold the policy of the other caches.
        def policy_variables(job)
          variables = []

          Array.wrap(inherited(job, :cache)).each do |cache|
            next unless cache.is_a?(Hash) && cache.present?

            case cache[:policy].to_s
            when 'push' then next
            when VARIABLE_REFERENCE then variables << (Regexp.last_match(1) || Regexp.last_match(2))
            else return []
            end
          end

          variables.uniq.presence
        end
      end
    end
  end
end
