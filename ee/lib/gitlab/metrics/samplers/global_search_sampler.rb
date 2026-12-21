# frozen_string_literal: true

module Gitlab
  module Metrics
    module Samplers
      class GlobalSearchSampler < BaseSampler
        DEFAULT_SAMPLING_INTERVAL_SECONDS = 60

        def sample
          sample_elastic_metrics
        end

        private

        def sample_elastic_metrics
          ::Elastic::MetricsUpdateService.new.execute
        rescue StandardError => e
          Gitlab::ErrorTracking.track_exception(e)
        end
      end
    end
  end
end
