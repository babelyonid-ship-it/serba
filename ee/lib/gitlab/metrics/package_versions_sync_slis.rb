# frozen_string_literal: true

module Gitlab
  module Metrics
    # Package versions sync runs that stopped early, by reason and database health indicator.
    # See https://gitlab.com/gitlab-org/gitlab/-/work_items/647254.
    module PackageVersionsSyncSlis
      include Gitlab::Metrics::SliConfig

      sidekiq_enabled!

      STOPPED_COUNTER = :gitlab_package_versions_sync_stopped_total
      NO_INDICATOR = 'none'

      class << self
        # @note Creates every label set at zero, because increase() can't see a series that first appears at 1.
        def initialize_slis!
          possible_labels.each { |labels| stopped_counter.increment(labels, 0) }
        end

        def record_stop(reason:, indicator:)
          stopped_counter.increment(reason: reason, indicator: indicator || NO_INDICATOR)
        end

        def indicator_label(indicator_class)
          indicator_class.name.demodulize.underscore
        end

        private

        def stopped_counter
          Gitlab::Metrics.counter(STOPPED_COUNTER,
            'Package versions sync runs that stopped before finishing, by reason and database health indicator')
        end

        def possible_labels
          indicators = Gitlab::Database::HealthStatus::DEFAULT_INDICATORS.map { |klass| indicator_label(klass) }

          [
            { reason: 'time_budget', indicator: NO_INDICATOR },
            { reason: 'database_writes_disabled', indicator: NO_INDICATOR },
            *indicators.map { |indicator| { reason: 'database_health', indicator: indicator } }
          ]
        end
      end
    end
  end
end
