# frozen_string_literal: true

module Gitlab
  module BackgroundOperation
    class CiRunningBuildsDeleteStale < BaseOperationWorker
      operation_name :delete_all
      feature_category :continuous_integration
      cursor :id

      scope_to ->(relation) {
        Feature.enabled?(:ci_running_builds_delete_stale, :instance) ? relation : relation.where('1 = 0') # rubocop:disable CodeReuse/ActiveRecord -- Empties the batch relation
      }
      # Rows an earlier run kept can go stale once their build stops, so every run starts again from the lowest id
      reset_cursor!

      def perform
        each_sub_batch do |sub_batch|
          ::Ci::RunningBuild.id_in(sub_batch.select(:id)).delete_stale
        end
      end
    end
  end
end
