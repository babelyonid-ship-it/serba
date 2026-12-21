# frozen_string_literal: true

module Search
  module Zoekt
    # For workers whose writes are a small share of WAL: they defer on every database health indicator except
    # WriteAheadLog, because pausing them delays indexing without reducing the WAL archive backlog.
    module SkipWalHealthIndicator
      extend ActiveSupport::Concern

      INDICATORS = [
        ::Gitlab::Database::HealthStatus::Indicators::AutovacuumActiveOnTable,
        ::Gitlab::Database::HealthStatus::Indicators::PatroniApdex,
        ::Gitlab::Database::HealthStatus::Indicators::WalRate
      ].freeze

      GROUPS = %i[indexing rollout].freeze

      class_methods do
        def skip_wal_health_indicator(group)
          raise ArgumentError, "Unknown group: #{group.inspect}" unless GROUPS.include?(group)

          set_class_attribute(:skip_wal_health_indicator_group, group)
        end

        def database_health_check_attrs
          attrs = super
          return attrs unless attrs && skip_wal_health_indicator?

          indicators = attrs[:indicators] || ::Gitlab::Database::HealthStatus::DEFAULT_INDICATORS
          attrs.merge(indicators: indicators - [::Gitlab::Database::HealthStatus::Indicators::WriteAheadLog])
        end

        private

        def skip_wal_health_indicator?
          case get_class_attribute(:skip_wal_health_indicator_group)
          when :indexing
            Feature.enabled?(:zoekt_indexing_skip_wal_health_check, Feature.current_request)
          when :rollout
            Feature.enabled?(:zoekt_rollout_skip_wal_health_check, Feature.current_request)
          else
            false
          end
        end
      end
    end
  end
end
