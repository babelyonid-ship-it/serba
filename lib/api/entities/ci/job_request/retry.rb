# frozen_string_literal: true

module API
  module Entities
    module Ci
      module JobRequest
        class Retry < Grape::Entity
          expose :count, documentation: {
            type: 'Integer', example: 1,
            desc: 'Number of times the job has been retried in the pipeline, automatically or by a user. ' \
              'Same value as `CI_JOB_RETRY_COUNT`.'
          }
          expose :max, documentation: {
            type: 'Integer', example: 2, desc: 'Value of `retry:max`, or `0` if it is not set.'
          }
          expose :when, documentation: {
            type: 'String', is_array: true, example: %w[runner_system_failure],
            desc: 'Failure reasons of `retry:when`, including legacy aliases. ' \
              '`always` matches every failure reason that GitLab can retry. ' \
              'Applies only when `max` is greater than `0`.'
          }
          expose :exit_codes, documentation: {
            type: 'Integer', is_array: true, example: [137], desc: 'Exit codes of `retry:exit_codes`.'
          }
        end
      end
    end
  end
end
