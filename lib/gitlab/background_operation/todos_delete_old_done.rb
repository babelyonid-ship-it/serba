# frozen_string_literal: true

module Gitlab
  module BackgroundOperation
    class TodosDeleteOldDone < BaseOperationWorker
      operation_name :delete_all
      feature_category :notifications
      cursor :id

      scope_to ->(relation) {
        Feature.enabled?(:todos_retention_policy, :instance, type: :ops) ? relation : relation.where('1 = 0') # rubocop:disable CodeReuse/ActiveRecord -- Empties the batch relation
      }
      reset_cursor!

      def perform
        cutoff = ::Todo::RETENTION_PERIOD.ago

        each_sub_batch do |sub_batch|
          # rubocop:disable CodeReuse/ActiveRecord -- Bulk delete on the batch relation
          # rubocop:disable Rails/WhereRange -- Explicit operator reads clearer than a beginless range
          sub_batch.klass
            .where(id: sub_batch.select(:id))
            .where(state: :done)
            .where('updated_at < ?', cutoff)
            .delete_all
          # rubocop:enable CodeReuse/ActiveRecord
          # rubocop:enable Rails/WhereRange
        end
      end
    end
  end
end
