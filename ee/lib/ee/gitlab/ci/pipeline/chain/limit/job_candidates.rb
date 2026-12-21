# frozen_string_literal: true

module EE
  module Gitlab
    module Ci
      module Pipeline
        module Chain
          module Limit
            # The pipeline execution context adds up the jobs of the policy pipelines. Policy pipelines skip
            # this step, so the project pipeline checks the total once and the error has its failure reason.
            module JobCandidates
              extend ::Gitlab::Utils::Override

              override :perform!
              def perform!
                return if pipeline_execution_context.creating_policy_pipeline?

                super
              end

              private

              override :job_candidates_count
              def job_candidates_count
                super + policy_job_candidates_count
              end

              override :message
              def message
                return super if policy_job_candidates_count == 0

                "The number of jobs defined in the configuration and in pipeline execution policies " \
                  "(#{job_candidates_count}: #{config_job_candidates_count} in the configuration, " \
                  "#{policy_job_candidates_count} in pipeline execution policies) " \
                  "exceeds the limit of #{limit}. " \
                  "Remove jobs that `rules` always exclude, or split the configuration with parent-child pipelines."
              end

              def policy_job_candidates_count
                pipeline_execution_context.job_candidates_count
              end

              def pipeline_execution_context
                command.pipeline_policy_context.pipeline_execution_context
              end
            end
          end
        end
      end
    end
  end
end
