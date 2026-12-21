# frozen_string_literal: true

module ClickHouse # rubocop:disable Gitlab/BoundedContexts -- existing module
  module Finders
    module Ci
      # Queueing delay percentiles per 5-minute bucket of job start time, aggregated at query time
      # from siphon_p_ci_builds. Replaces the legacy ci_finished_builds aggregates read by
      # Ci::Runners::CollectQueueingHistoryService.
      # rubocop: disable CodeReuse/ActiveRecord -- ClickHouse query builder, not ActiveRecord
      class SiphonQueueingHistoryFinder
        BUILDS_TABLE = 'siphon_p_ci_builds'
        RUNNERS_TABLE = 'siphon_ci_runners'
        RUNNER_NAMESPACES_TABLE = 'siphon_ci_runner_namespaces'
        SUBQUERY_ALIAS = 'finished_builds'
        BUCKET_SECONDS = 5.minutes.to_i
        REPORTED_STATUSES = %w[success failed].freeze
        # Without this, projection filtering scans by_traversal_path_started_at across every granule
        # (13-20 s on GitLab.com vs under 1 s).
        PROJECTION_NAME = 'by_started_hour_runner_id'

        def initialize(from_time:, to_time:, percentiles:, runner_type: nil, owner_namespace: nil)
          @from_time = from_time
          @to_time = to_time
          @percentiles = percentiles
          @runner_type = runner_type
          @owner_namespace = owner_namespace
        end

        def execute
          ::ClickHouse::Client.select(query, :main)
        end

        def query
          outer = ClickHouse::Client::QueryBuilder.new(builds_query, SUBQUERY_ALIAS)

          outer
            .select(outer[:time], *percentile_selects(outer))
            .where(outer[:is_deleted].eq(0))
            .where(outer[:is_reported_status].eq(1))
            .group(:time)
            .order(:time)
            .settings(preferred_optimize_projection_name: PROJECTION_NAME)
        end

        private

        attr_reader :from_time, :to_time, :percentiles, :runner_type, :owner_namespace

        # @note Filters run before deduplication. started_at, queued_at and type don't change once a job
        #   starts, so any() is enough for them; status and _siphon_deleted need argMax. Siphon delete
        #   markers carry only the key columns, so a deleted build counts until its versions are merged.
        def builds_query
          builds = ClickHouse::Client::QueryBuilder.new(BUILDS_TABLE)
          started_at = builds[:started_at]
          started_hour = builds.func('toStartOfHour', [started_at])

          query = builds
            .select(
              :id,
              :partition_id,
              builds.func('any', [builds.func('toStartOfInterval', [started_at, Arel.sql('INTERVAL 5 MINUTE')])])
                .as('time'),
              builds.func('any', [queueing_ms(builds)]).as('queueing_ms'),
              builds.func('argMax', [builds[:status].in(REPORTED_STATUSES), builds[:_siphon_replicated_at]])
                .as('is_reported_status'),
              builds.func('argMax', [builds[:_siphon_deleted], builds[:_siphon_replicated_at]]).as('is_deleted')
            )
            .where(started_at.gteq(datetime(window_start)))
            .where(started_at.lt(datetime(window_end)))
            # Lets by_started_hour_runner_id prune: ClickHouse doesn't derive its hour key from started_at.
            .where(started_hour.gteq(datetime(window_start.beginning_of_hour)))
            .where(started_hour.lteq(datetime((window_end - 1.second).beginning_of_hour)))
            .where(type: 'Ci::Build')
            .group(:id, :partition_id)

          runner_ids = runner_ids_query
          runner_ids ? query.where(runner_id: runner_ids) : query
        end

        # @note Like the legacy queueing_duration column, jobs without a usable queued_at count as 0 ms.
        def queueing_ms(builds)
          queued_at = builds[:queued_at]
          started_at = builds[:started_at]

          builds.func('if', [
            queued_at.not_eq(nil).and(started_at.gt(queued_at)),
            builds.func('age', [builds.quote('ms'), queued_at, started_at]),
            builds.quote(0)
          ])
        end

        # @note Only group runners have ci_runner_namespaces rows, so the owner filter implies GROUP_TYPE.
        #   Deleted runners aren't filtered out, because the legacy aggregates keep their builds too.
        def runner_ids_query
          if owner_namespace
            ClickHouse::Client::QueryBuilder.new(RUNNER_NAMESPACES_TABLE)
              .select(:runner_id)
              .where(traversal_path: owner_namespace.traversal_path(with_organization: true))
          elsif runner_type
            ClickHouse::Client::QueryBuilder.new(RUNNERS_TABLE).select(:id).where(runner_type: runner_type)
          end
        end

        # @note quantilesExactInclusive shares one aggregate state across percentiles and doesn't sample
        #   large buckets. Rounding drops float error (4842.9999 -> 4843) before the interval truncates it.
        def percentile_selects(outer)
          levels = percentiles.map { |percentile| percentile / 100.0 }.join(', ')
          quantiles = outer.func("quantilesExactInclusive(#{levels})", [outer[:queueing_ms]])

          percentiles.each_with_index.map do |percentile, index|
            quantile = outer.func('arrayElement', [quantiles, index + 1])
            outer.func('toIntervalMillisecond', [outer.func('round', [quantile, 3])]).as("p#{percentile}")
          end
        end

        # @note The legacy read keeps buckets whose start is within [from_time, to_time], compared at
        #   second precision. These are the matching started_at bounds, end exclusive.
        def window_start
          from = from_time.utc.change(usec: 0)
          bucket = floor_to_bucket(from)
          bucket == from ? bucket : bucket + BUCKET_SECONDS
        end

        def window_end
          floor_to_bucket(to_time.utc.change(usec: 0)) + BUCKET_SECONDS
        end

        def floor_to_bucket(time)
          Time.at((time.to_i / BUCKET_SECONDS) * BUCKET_SECONDS).utc
        end

        def datetime(time)
          Arel::Nodes::NamedFunction.new('toDateTime64', [
            Arel::Nodes.build_quoted(time.strftime('%Y-%m-%d %H:%M:%S')), 6, Arel::Nodes.build_quoted('UTC')
          ])
        end
      end
      # rubocop: enable CodeReuse/ActiveRecord
    end
  end
end
