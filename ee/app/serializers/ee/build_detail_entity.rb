# frozen_string_literal: true

module EE
  module BuildDetailEntity
    extend ActiveSupport::Concern

    prepended do
      expose :runners do
        expose :quota, if: ->(build, _) {
                             project.shared_runners_minutes_limit_enabled? &&
                               Ability.allowed?(current_user, :read_ci_minutes_limited_summary, build)
                           } do
          expose :used do |_runner|
            project.ci_minutes_usage.total_minutes_used
          end

          expose :limit do |_runner|
            project.ci_minutes_usage.quota.total
          end
        end
      end
    end
  end
end
