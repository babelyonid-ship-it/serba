# frozen_string_literal: true

module Gitlab
  module Middleware
    class GraphqlNamespaceAttribution
      JSON_MEDIA_TYPE = 'application/json'
      MAX_BODY_BYTES = 65_536
      DURATION_PRECISION = 6
      MAX_LOGGED_QUERIES = 10

      def initialize(app)
        @app = app
      end

      def call(env)
        request = ::Rack::Request.new(env)
        record(request) if graphql_request?(request) && enabled?

        @app.call(env)
      end

      private

      def graphql_request?(request)
        return false unless request.get? || request.post?

        request.path.delete_prefix(::Gitlab.config.gitlab.relative_url_root)
          .match?(::Gitlab::RateLimit::RequestClassification::GRAPHQL_PATH_REGEX)
      end

      def enabled?
        ::Feature.enabled?(:log_graphql_namespace_attribution, ::Feature.current_request)
      end

      def record(request)
        before = counters
        cpu_started_at = ::Gitlab::Metrics::System.thread_cpu_time
        started_at = monotonic_time

        attribution = attribution(request)
        parsed_at = monotonic_time
        root_ids = look_up_root_ids(attribution.full_paths)
        plans = look_up_plans(root_ids.values.compact.uniq)
        finished_at = monotonic_time

        ::Gitlab::Instrumentation::GraphqlNamespaceAttribution.store({
          attributed: attribution.attributed?,
          reason: attribution.reason&.to_s,
          full_path_count: attribution.full_paths.size,
          token_count: attribution.token_count,
          **(attribution.attributed? ? namespaces(root_ids, plans) : {}),
          query_count: attribution.queries.size.nonzero?,
          queries: queries_log(attribution.queries, root_ids, plans),
          duration_s: (finished_at - started_at).round(DURATION_PRECISION),
          parse_duration_s: (parsed_at - started_at).round(DURATION_PRECISION),
          lookup_duration_s: (finished_at - parsed_at).round(DURATION_PRECISION),
          cpu_s: ::Gitlab::Metrics::System.thread_cpu_duration(cpu_started_at)&.round(DURATION_PRECISION),
          **counters.to_h { |key, value| [key, (value - before[key]).round(DURATION_PRECISION)] }
        }.compact)
      rescue StandardError => e
        ::Gitlab::ErrorTracking.track_and_raise_for_dev_exception(e)
      end

      def attribution(request)
        body = body(request)
        return unattributable(:body_too_large) unless body
        return unattributable(:unsupported_content_type) unless body.empty? || request.media_type == JSON_MEDIA_TYPE

        attribution_for(json_params(body).merge(request.GET))
      # Rails answers 400 to a request it cannot parse and writes no request log line, so these
      # reasons seldom reach the log. The rescues keep such requests out of error tracking.
      rescue JSON::ParserError
        unattributable(:invalid_json)
      rescue ::Rack::QueryParser::ParameterTypeError, ::Rack::QueryParser::InvalidParameterError,
        ::Rack::QueryParser::QueryLimitError
        unattributable(:invalid_params)
      end

      def body(request)
        return if request.content_length.to_i > MAX_BODY_BYTES

        input = request.body
        return '' unless input

        body = input.read(MAX_BODY_BYTES + 1).to_s
        input.rewind
        body if body.bytesize <= MAX_BODY_BYTES
      end

      def json_params(body)
        return {} if body.empty?

        params = ::Gitlab::Json::SafeParser.parse(body)
        params.is_a?(Hash) ? params : { '_json' => params }
      end

      def attribution_for(params)
        ::Gitlab::Graphql::NamespaceAttribution.new(params).execute
      end

      def unattributable(reason)
        ::Gitlab::Graphql::NamespaceAttribution::Result.unattributable(reason)
      end

      def look_up_root_ids(full_paths)
        full_paths.to_h do |full_path|
          [full_path.downcase, ::Gitlab::RateLimit::TargetNamespace.id_for_full_path(full_path)]
        end
      end

      def look_up_plans(root_ids)
        root_ids.index_with { |root_id| ::Gitlab::RateLimit::TargetNamespace.plan_for(root_id) }
      end

      def namespaces(root_ids, plans)
        resolved = root_ids.values.compact.uniq

        {
          root_namespace_ids: resolved.map(&:to_i),
          unresolved_count: root_ids.values.count(&:nil?),
          plans: plans.values.compact.uniq
        }
      end

      # @note Only the first queries are logged, to bound the size of the log line.
      def queries_log(queries, root_ids, plans)
        queries.first(MAX_LOGGED_QUERIES).map do |query|
          ids = query.full_paths.map { |full_path| root_ids[full_path.downcase] }
          resolved = ids.compact.uniq

          {
            reason: query.reason&.to_s,
            root_namespace_ids: resolved.map(&:to_i),
            unresolved_count: ids.count(&:nil?).nonzero?,
            plans: plans.values_at(*resolved).compact.uniq
          }.compact_blank
        end.presence
      end

      def counters
        {
          db_count: ::Gitlab::SafeRequestStore[active_record.compose_metric_key(:count)].to_i,
          db_duration_s: active_record.load_balancing_metric_query_duration_keys
            .sum { |key| ::Gitlab::SafeRequestStore[key].to_f },
          redis_calls: ::Gitlab::Instrumentation::Redis.get_request_count,
          redis_duration_s: ::Gitlab::Instrumentation::Redis.query_time
        }
      end

      def active_record
        ::Gitlab::Metrics::Subscribers::ActiveRecord
      end

      def monotonic_time
        ::Gitlab::Metrics::System.monotonic_time
      end
    end
  end
end
