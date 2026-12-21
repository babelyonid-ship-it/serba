# frozen_string_literal: true

module Gitlab
  module SidekiqMiddleware
    class QueryAnalyzer
      def call(_worker, _job, _queue)
        ::Gitlab::Database::QueryAnalyzer.instance.within { yield }
      end
    end
  end
end
