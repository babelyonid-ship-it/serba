# frozen_string_literal: true

module Ai
  module ActiveContext
    module Code
      class RepositoryChunksDeleteWorker
        include ApplicationWorker
        include Ai::ActiveContext::Concerns::Loggable
        include Gitlab::ExclusiveLeaseHelpers
        prepend ::Geo::SkipSecondary

        CONCURRENCY_LIMIT = 50

        pause_control :active_context

        feature_category :semantic_code_search
        deduplicate :until_executing
        data_consistency :sticky
        urgency :low
        idempotent!
        defer_on_database_health_signal :gitlab_main, [:p_ai_active_context_code_repositories], 10.minutes
        concurrency_limit -> { CONCURRENCY_LIMIT }

        LEASE_TRY_AFTER = 2.seconds
        LEASE_RETRIES = 2
        RETRY_IN_IF_LOCKED = 10.minutes
        LEASE_TTL = 46.minutes

        def perform(id)
          return false unless ::Ai::ActiveContext::Collections::Code.indexing?

          repository = Ai::ActiveContext::Code::Repository.find_by_id(id)

          return false unless repository&.failed?

          in_lock(lease_key(id), ttl: LEASE_TTL, sleep_sec: LEASE_TRY_AFTER, retries: LEASE_RETRIES) do
            log_chunks_deletion(repository) do
              Deleter.run!(repository)
            end
          end
        rescue Gitlab::ExclusiveLeaseHelpers::FailedToObtainLockError
          self.class.perform_in(RETRY_IN_IF_LOCKED, id)
        end

        private

        def lease_key(id)
          "#{self.class.name}/#{id}"
        end

        def log_chunks_deletion(repository)
          logger.info(build_structured_payload(
            message: 'Chunks deletion started',
            ai_active_context_code_repository_id: repository.id,
            ::Labkit::Fields::GL_PROJECT_ID => repository.project_id,
            ::Labkit::Fields::GL_ORGANIZATION_ID => repository.project&.organization_id))

          yield

          logger.info(build_structured_payload(
            message: 'Chunks deletion done',
            ai_active_context_code_repository_id: repository.id,
            ::Labkit::Fields::GL_PROJECT_ID => repository.project_id,
            ::Labkit::Fields::GL_ORGANIZATION_ID => repository.project&.organization_id))
        end
      end
    end
  end
end
