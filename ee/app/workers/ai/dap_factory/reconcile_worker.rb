# frozen_string_literal: true

module Ai
  module DapFactory
    # Builds the triggers of an enabled Software Factory from its pinned version.
    class ReconcileWorker
      include ApplicationWorker
      include ::Gitlab::Loggable

      LeaseTakenError = Class.new(::Gitlab::SidekiqMiddleware::RetryError)
      TransientFailureError = Class.new(::Gitlab::SidekiqMiddleware::RetryError)
      LEASE_RETRY_DELAY = 30.seconds
      # About 4.5 hours of Sidekiq back-off. RetryError skips error tracking, so stop before an outage goes unnoticed.
      TRANSIENT_MAX_RETRIES = 10

      data_consistency :sticky
      urgency :low
      worker_has_external_dependencies!

      sidekiq_retry_in do |count, exception|
        case exception
        when LeaseTakenError then LEASE_RETRY_DELAY.to_i
        when TransientFailureError then :kill if count >= TRANSIENT_MAX_RETRIES
        end
      end

      sidekiq_retries_exhausted do |job, exception|
        new.record_retries_exhausted(job['args'].first, exception)
      end

      # The version is read when perform starts, so a newer Update or Publish during a running job gets its own run.
      deduplicate :until_executing
      idempotent!

      # A person waits for these triggers. The WAL archive and per-table autovacuum checks can signal stop for hours on
      # GitLab.com, and the job writes so few rows that waiting on them holds back almost no WAL, so it skips them.
      defer_on_database_health_signal :gitlab_main_org,
        indicators: [
          ::Gitlab::Database::HealthStatus::Indicators::PatroniApdex,
          ::Gitlab::Database::HealthStatus::Indicators::WalRate
        ]

      feature_category :dap_triggers

      def perform(factory_consumer_id, user_id)
        consumer = ::Ai::Catalog::ItemConsumer.find_by_id(factory_consumer_id)
        return unless consumer

        version = consumer.pinned_version
        user = User.find_by_id(user_id)
        return refuse(consumer, version, :no_user) unless user

        configuration = EnabledConfiguration.new(consumer).configuration
        return refuse(consumer, version, :no_configuration) unless configuration

        result = ReconcileService.new(factory_consumer: consumer, current_user: user, configuration: configuration)
          .execute
        raise LeaseTakenError, result.message if result.reason == :lease_taken
        return stop_retrying(consumer) if result.reason == :not_enabled

        retrying = result.payload.fetch(:retryable, false)
        ReconcileResult.from_response(result, version: version.version, retrying: retrying).save(consumer)
        return if result.success?

        log_failure(consumer, result.reason, result.message)
        raise TransientFailureError, result.message if retrying
      end

      def record_retries_exhausted(factory_consumer_id, exception)
        consumer = ::Ai::Catalog::ItemConsumer.find_by_id(factory_consumer_id)
        return unless consumer

        log_failure(consumer, :retries_exhausted, "#{exception.class}: #{exception.message}")

        previous = ReconcileResult.for(consumer) if exception.is_a?(TransientFailureError)
        result = previous&.without_retry || ReconcileResult.new(
          status: ReconcileResult::FAILED, version: consumer.pinned_version&.version, reason: 'retries_exhausted'
        )
        result.save(consumer)
      end

      private

      def stop_retrying(consumer)
        previous = ReconcileResult.for(consumer)
        previous.without_retry.save(consumer) if previous&.retrying?
      end

      def refuse(consumer, version, reason)
        ReconcileResult.new(status: ReconcileResult::FAILED, version: version&.version, reason: reason.to_s)
          .save(consumer)
        log_failure(consumer, reason)
      end

      def log_failure(consumer, reason, error_message = nil)
        ::Gitlab::AppJsonLogger.warn(
          build_structured_payload_labkit(
            Labkit::Fields::LOG_MESSAGE => 'Software Factory triggers were not built',
            Labkit::Fields::ERROR_TYPE => reason.to_s,
            Labkit::Fields::GL_PROJECT_ID => consumer.project_id,
            Labkit::Fields::ERROR_MESSAGE => error_message,
            factory_consumer_id: consumer.id
          )
        )
      end
    end
  end
end
