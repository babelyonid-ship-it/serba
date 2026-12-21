# frozen_string_literal: true

module Search
  module Elastic
    class IndexInitialBulkCronWorker # rubocop:disable Scalability/IdempotentWorker -- cron worker
      include ::Elastic::BulkCronWorker

      urgency :low
      defer_on_database_health_signal :gitlab_main
      data_consistency :sticky

      private

      def service
        ::Elastic::ProcessInitialBookkeepingService.new
      end

      # @note A batch without a max score can hold refs queued after the job's WAL location, so it reads the primary.
      def process_shard(shard_number, max_score = nil)
        return super if max_score || !max_score_enabled?

        ::Gitlab::Database::LoadBalancing::SessionMap
          .with_sessions(::Gitlab::Database::LoadBalancing.base_models)
          .use_primary { super }
      end

      def with_job_args(shard_number)
        return super unless max_score_enabled?

        # Only the primary's WAL location covers every ref at or below max_score.
        ::Gitlab::Database::LoadBalancing::SessionMap
          .with_sessions(::Gitlab::Database::LoadBalancing.base_models)
          .use_primary { yield [shard_number, service.class.max_score(shard_number)] }
      end

      def max_score_enabled?
        Feature.enabled?(:search_elastic_initial_bulk_index_max_score, Feature.current_request)
      end
    end
  end
end
