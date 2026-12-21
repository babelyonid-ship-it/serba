# frozen_string_literal: true

module Ai
  module ActiveContext
    module Code
      class RepositoryIndexWorker
        include ApplicationWorker
        include Ai::ActiveContext::Concerns::Loggable
        include Gitlab::ExclusiveLeaseHelpers
        prepend ::Geo::SkipSecondary

        CONCURRENCY_LIMIT = 50

        pause_control :active_context

        feature_category :semantic_code_search
        deduplicate :until_executing, including_scheduled: true
        data_consistency :sticky
        urgency :low
        idempotent!
        defer_on_database_health_signal :gitlab_main, [:p_ai_active_context_code_repositories], 10.minutes
        concurrency_limit -> { CONCURRENCY_LIMIT }

        LEASE_TRY_AFTER = 2.seconds
        LEASE_RETRIES = 2
        RETRY_IN_IF_LOCKED = 10.minutes
        PUSH_INDEXING_DELAY = 1.minute
        LEASE_TTL = 46.minutes

        OUTCOME_SUCCESS = 'success'
        # The service handled the failure and recorded it on the repository
        OUTCOME_FAILED = 'failed'
        # The service raised an unexpected error, which Sidekiq retries
        OUTCOME_ERROR = 'error'
        OUTCOME_INTERRUPTED = 'interrupted'

        def self.perform_with_push_delay(repository)
          if ::Gitlab::Saas.feature_available?(:gitlab_com_subscriptions)
            perform_in(PUSH_INDEXING_DELAY, repository.id)
          else
            perform_async(repository.id)
          end
        end

        def perform(id)
          return false unless ::Ai::ActiveContext::Collections::Code.indexing?

          repository = Ai::ActiveContext::Code::Repository.find_by_id(id)

          return false unless repository&.pending? || repository&.ready? || repository&.pending_retry?

          in_lock(lease_key(id), ttl: LEASE_TTL, sleep_sec: LEASE_TRY_AFTER, retries: LEASE_RETRIES) do
            if repository.pending?
              log_indexing(repository, 'initial') do
                InitialIndexingService.execute(repository)
              end
            elsif repository.pending_retry?
              log_indexing(repository, 'retry_initial') do
                InitialIndexingService.execute(repository)
              end
            elsif repository.ready?
              log_indexing(repository, 'incremental') do
                IncrementalIndexingService.execute(repository)
              end
            end
          end
        rescue Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError
          self.class.perform_in(RETRY_IN_IF_LOCKED, id)
        end

        def lease_key(id)
          "#{self.class.name}/#{id}"
        end

        def log_indexing(repository, indexing_mode)
          log_params = {
            ai_active_context_code_repository_id: repository.id,
            ::Labkit::Fields::GL_PROJECT_ID => repository.project_id,
            ::Labkit::Fields::GL_ORGANIZATION_ID => repository.project&.organization_id,
            enabled_namespace_id: repository.enabled_namespace_id,
            indexing_mode: indexing_mode
          }

          logger.info(build_structured_payload(message: 'Indexing started', **log_params))

          start_time = ::Gitlab::Metrics::System.monotonic_time

          begin
            response = yield
            outcome, failure_reason = outcome_and_failure_reason_from_response(response)
          rescue StandardError, Sidekiq::Shutdown => e
            outcome, failure_reason = outcome_and_failure_reason_from_error(e)
            raise
          ensure
            payload = build_structured_payload(
              message: 'Indexing done',
              **log_params,
              outcome: outcome,
              failure_reason: failure_reason&.to_s,
              ::Labkit::Fields::DURATION_S => (::Gitlab::Metrics::System.monotonic_time - start_time)
                .round(::Gitlab::InstrumentationHelper::DURATION_PRECISION))

            outcome == OUTCOME_ERROR ? logger.error(payload) : logger.info(payload)
          end
        end

        def outcome_and_failure_reason_from_response(response)
          return [OUTCOME_SUCCESS, nil] if response.success?
          return [OUTCOME_INTERRUPTED, nil] if response.reason == :interrupted

          [OUTCOME_FAILED, response.reason]
        end

        def outcome_and_failure_reason_from_error(error)
          if error.is_a?(Ai::ActiveContext::Code::IndexerBase::Interrupted) || error.is_a?(Sidekiq::Shutdown)
            return [OUTCOME_INTERRUPTED, nil]
          end

          [OUTCOME_ERROR, :unknown]
        end
      end
    end
  end
end
