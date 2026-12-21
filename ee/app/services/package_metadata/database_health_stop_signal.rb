# frozen_string_literal: true

module PackageMetadata
  # Stops the sync on the time budget, the database writes flag or database health, and remembers the
  # first reason: time_budget, database_writes_disabled, or database_health with its indicator, such as wal_rate.
  # Of several stopping indicators it keeps the first; database_health_status.log has a line for each.
  class DatabaseHealthStopSignal < StopSignal
    CHECK_INTERVAL = 1.minute
    DatabaseHealthStatusChecker = Struct.new(:id, :job_class_name)

    attr_reader :stop_reason, :stop_indicator

    # @param lease [Gitlab::ExclusiveLease] the lease the sync holds
    # @param max_lease_length [ActiveSupport::Duration] the lease's full length
    # @param max_duration [ActiveSupport::Duration] how long the sync may run
    # @param tables [Array<String>] the tables whose health pauses the sync
    def initialize(lease, max_lease_length, max_duration, tables:)
      super(lease, max_lease_length, max_duration)
      @tables = tables
    end

    def stop?
      return record_stop('time_budget') if super

      stop_requested?
    end

    # @note Yields once per signal, and only after a stop.
    def report_stop
      return if @stop_reported || !stop_reason

      @stop_reported = true
      yield stop_reason, stop_indicator
    end

    private

    def record_stop(reason, indicator = nil)
      unless @stop_reason
        @stop_reason = reason
        @stop_indicator = indicator
      end

      true
    end

    # @note Evaluates at most once per CHECK_INTERVAL, because the WAL indicators query Prometheus.
    # @return [Boolean]
    def stop_requested?
      return true if @stop_requested
      return false if @checked_at && Gitlab::Metrics::System.monotonic_time - @checked_at < CHECK_INTERVAL

      @checked_at = Gitlab::Metrics::System.monotonic_time
      @stop_requested = database_writes_disabled? || database_unhealthy?
    end

    # @note Sidekiq memoizes flags for the whole job, so the reset lets a running sync see a flip.
    def database_writes_disabled?
      Feature.reset
      return false if Feature.enabled?(:sync_package_versions_database_writes, :instance)

      Gitlab::AppJsonLogger.info(Labkit::Fields::CLASS_NAME => self.class.name, event: 'package_version_sync',
        phase: 'database_writes_disabled', message: 'Stopping: sync_package_versions_database_writes is disabled')
      record_stop('database_writes_disabled')
    end

    def database_unhealthy?
      context = Gitlab::Database::HealthStatus::Context.new(
        DatabaseHealthStatusChecker.new(nil, self.class.name), ::PackageMetadata::ApplicationRecord.connection, @tables)
      stop = Gitlab::Database::HealthStatus.evaluate(context).find(&:stop?)
      return false unless stop

      record_stop('database_health', ::Gitlab::Metrics::PackageVersionsSyncSlis.indicator_label(stop.indicator_class))
    end
  end
end
