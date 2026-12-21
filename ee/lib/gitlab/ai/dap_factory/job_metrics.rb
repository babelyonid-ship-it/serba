# frozen_string_literal: true

module Gitlab
  module Ai
    module DapFactory
      # Most jobs end after one Gitaly call that finds the file unchanged, so the per-worker Sidekiq metrics,
      # such as sidekiq_jobs_gitaly_seconds, cannot separate them from the cost of real work.
      module JobMetrics
        class << self
          def record(worker:, outcome:, path: :none)
            labels = { worker: worker.name, outcome: outcome.to_s, path: path.to_s }

            jobs_counter.increment(labels)
            gitaly_seconds_counter.increment(labels, ::Gitlab::GitalyClient.query_time)
            gitaly_calls_counter.increment(labels, ::Gitlab::GitalyClient.get_request_count)
          end

          private

          def jobs_counter
            ::Gitlab::Metrics.counter(
              :gitlab_dap_factory_configuration_jobs_total,
              'Software Factory configuration jobs, by worker, outcome, and path'
            )
          end

          def gitaly_seconds_counter
            ::Gitlab::Metrics.counter(
              :gitlab_dap_factory_configuration_gitaly_seconds_total,
              'Gitaly time spent by Software Factory configuration jobs, by worker, outcome, and path'
            )
          end

          def gitaly_calls_counter
            ::Gitlab::Metrics.counter(
              :gitlab_dap_factory_configuration_gitaly_calls_total,
              'Gitaly calls made by Software Factory configuration jobs, by worker, outcome, and path'
            )
          end
        end
      end
    end
  end
end
