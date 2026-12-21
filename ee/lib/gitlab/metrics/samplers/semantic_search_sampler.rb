# frozen_string_literal: true

module Gitlab
  module Metrics
    module Samplers
      class SemanticSearchSampler < BaseSampler
        DEFAULT_SAMPLING_INTERVAL_SECONDS = 60

        def sample
          ::Ai::ActiveContext::MetricsUpdateService.new.execute
        rescue StandardError => e
          Gitlab::ErrorTracking.track_exception(e)
        end
      end
    end
  end
end
