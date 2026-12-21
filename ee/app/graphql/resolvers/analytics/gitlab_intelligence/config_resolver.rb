# frozen_string_literal: true

module Resolvers
  module Analytics
    module GitlabIntelligence
      class ConfigResolver < BaseResolver
        type ::Types::Analytics::GitlabIntelligence::ConfigType, null: true

        def resolve
          return unless Ability.allowed?(current_user, :read_gitlab_intelligence)

          { data_source_clickhouse: ::Gitlab::ClickHouse.globally_enabled_for_analytics? }
        end
      end
    end
  end
end
