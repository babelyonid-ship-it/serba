# frozen_string_literal: true

module Namespaces
  class ScheduleAggregationWorker
    include ApplicationWorker

    data_consistency :always

    sidekiq_options retry: 3

    queue_namespace :update_namespace_statistics
    feature_category :source_code_management
    idempotent!
    deduplicate :until_executing, including_scheduled: true

    ROOT_DELAY = 1.minute

    # @note The delay keeps the dedup key alive, so jobs for one root namespace merge.
    def self.schedule_for(namespace)
      return unless namespace

      perform_in(ROOT_DELAY, namespace.traversal_ids.first || namespace.id)
    end

    def perform(namespace_id)
      return unless aggregation_schedules_table_exists?

      namespace = Namespace.find_by_id(namespace_id)
      return unless namespace

      root_id = namespace.traversal_ids.first || namespace.root_ancestor.id

      Namespace::AggregationSchedule.safe_find_or_create_by(namespace_id: root_id)
    end

    private

    # On db/post_migrate/20180529152628_schedule_to_archive_legacy_traces.rb
    # traces are archived through build.trace.archive, which in consequence
    # calls UpdateProjectStatistics#schedule_namespace_statistics_worker.
    #
    # The migration and specs fails since NamespaceAggregationSchedule table
    # does not exist at that point.
    # https://gitlab.com/gitlab-org/gitlab-foss/issues/50712
    def aggregation_schedules_table_exists?
      return true unless Rails.env.test?

      Namespace::AggregationSchedule.table_exists?
    end
  end
end
