# frozen_string_literal: true

module EE
  module Gitlab
    module Ci
      module Pipeline
        module Chain
          module Seed
            extend ::Gitlab::Utils::Override
            include ::Gitlab::Utils::StrongMemoize

            POLICY_TIMEOUT_MESSAGE = 'Pipeline execution policies share this time limit ' \
              'and used %{seconds} seconds of it.'

            override :perform!
            def perform!
              return handle_timeout(no_seed_time_left_error) if no_seed_time_left?

              super
            ensure
              add_seed_seconds_used
            end

            private

            # @note The policy pipelines and the project pipeline share one seed timeout.
            override :seed_timeout
            def seed_timeout
              return super unless shared_seed_timeout?

              super - pipeline_execution_context.seed_seconds_used
            end

            override :timeout_message
            def timeout_message
              seconds_used = pipeline_execution_context.seed_seconds_used.round(1)
              return super unless shared_seed_timeout? && seconds_used > 0

              "#{super} #{format(POLICY_TIMEOUT_MESSAGE, seconds: seconds_used)}"
            end

            override :timeout_log_attributes
            def timeout_log_attributes
              super.merge(
                creating_policy_pipeline: pipeline_execution_context.creating_policy_pipeline?,
                previous_seed_duration_s: pipeline_execution_context.seed_seconds_used
              )
            end

            # @note The earlier pipelines used up the shared seed timeout, so we skip evaluating the jobs.
            def no_seed_time_left?
              seed_timeout_enabled? && shared_seed_timeout? && seed_timeout <= 0
            end

            def no_seed_time_left_error
              ::Gitlab::Ci::Pipeline::Seed::Context::TimeoutError.new('Timed out before evaluating rules')
            end

            def add_seed_seconds_used
              return unless shared_seed_timeout?
              return unless strong_memoized?(:context)

              pipeline_execution_context.add_seed_seconds_used(context.seconds_since_deadline_set)
            end

            def shared_seed_timeout?
              ::Feature.enabled?(:ci_pipeline_shared_seed_timeout, project)
            end
            strong_memoize_attr :shared_seed_timeout?

            def pipeline_execution_context
              command.pipeline_policy_context.pipeline_execution_context
            end
            strong_memoize_attr :pipeline_execution_context
          end
        end
      end
    end
  end
end
