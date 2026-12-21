# frozen_string_literal: true

module Gitlab
  module Memory
    class Watchdog
      module Monitor
        class UniqueMemoryGrowth
          include Gitlab::Loggable

          attr_reader :max_mem_growth

          def initialize(max_mem_growth:, track_primary_memory: false, logger: Gitlab::AppLogger)
            @max_mem_growth = max_mem_growth
            @track_primary_memory = track_primary_memory
            @logger = logger
            @unreadable_reference_logged = false
          end

          def call
            worker_uss = Gitlab::Metrics::System.memory_usage_uss_pss[:uss]
            reference_uss = reference_mem[:uss]

            # A reference of 0 gives a limit of 0, which restarts the worker, so log the cause.
            log_unreadable_reference unless reference_uss > 0

            memory_limit = max_mem_growth * reference_uss

            return { threshold_violated: false, payload: {} } if worker_uss <= memory_limit

            { threshold_violated: true, payload: payload(worker_uss, reference_uss, memory_limit) }
          end

          private

          def payload(worker_uss, reference_uss, memory_limit)
            {
              message: 'memory limit exceeded',
              memwd_uss_bytes: worker_uss,
              memwd_ref_uss_bytes: reference_uss,
              memwd_max_uss_bytes: memory_limit
            }
          end

          # @note With track_primary_memory, a forked worker reads the primary on every check, because its USS grows
          #   as workers diverge, and keeps the highest value, because a new fork shares the primary's pages again.
          #   Otherwise, the reference is read once after the application has booted.
          def reference_mem
            return @reference_mem ||= read_reference_mem unless @track_primary_memory && forked_from_primary?

            current = read_reference_mem
            @reference_mem = current if @reference_mem.nil? || current[:uss] > @reference_mem[:uss]
            @reference_mem
          end

          def log_unreadable_reference
            return if @unreadable_reference_logged

            @unreadable_reference_logged = true
            @logger.warn(build_structured_payload_labkit(
              message: 'unique memory reference could not be read',
              pid: Process.pid,
              worker_id: ::Prometheus::PidProvider.worker_id
            ))
          end

          def read_reference_mem
            Gitlab::Metrics::System.memory_usage_uss_pss(pid: Gitlab::Cluster::PRIMARY_PID)
          end

          def forked_from_primary?
            Gitlab::Cluster::PRIMARY_PID != Process.pid
          end
        end
      end
    end
  end
end
