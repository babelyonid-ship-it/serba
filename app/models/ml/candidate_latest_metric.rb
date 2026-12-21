# frozen_string_literal: true

module Ml
  class CandidateLatestMetric < ApplicationRecord
    INSERT_BATCH_SIZE = 250

    belongs_to :candidate, class_name: 'Ml::Candidate'
    belongs_to :experiment, class_name: 'Ml::Experiment'
    belongs_to :project

    scope :for_candidates, ->(candidates) { where(candidate_id: candidates.select(:id)) }

    BACKFILL_MIGRATION = 'BackfillMlCandidateLatestMetrics'

    # @note The WHERE keeps the highest metric_id, so concurrent writes converge in any order; a metric without a value
    #   leaves its row. The run is read FOR KEY SHARE, so a promotion (FOR UPDATE on experiment_id) and a write wait
    #   for each other. Large batches insert history in request order, then upsert the latest rows, in one transaction.
    def self.insert_metrics(candidate, metrics)
      return if metrics.empty?

      now = Time.current
      return insert_metrics_statement(candidate, metrics, now) if metrics.size <= INSERT_BATCH_SIZE

      transaction do
        latest_ids = {}
        metrics.each_slice(INSERT_BATCH_SIZE) do |slice|
          insert_history(candidate, slice, now).each do |row|
            latest_ids[row['name']] = [latest_ids[row['name']], row['id']].compact.max unless row['value'].nil?
          end
        end

        # Byte order, like COLLATE "C" in the upsert, so concurrent requests for a run lock its rows in one order.
        latest_ids.sort.each_slice(INSERT_BATCH_SIZE) { |slice| upsert_latest(candidate, slice.map(&:last)) }
      end
    end

    def self.sync_experiment(candidate)
      where(candidate_id: candidate.id)
        .where.not(experiment_id: candidate.experiment_id)
        .update_all(experiment_id: candidate.experiment_id)
    end

    def self.read_for_project?(project_id)
      Feature.enabled?(:read_ml_candidate_latest_metrics, Project.actor_from_id(project_id)) && backfill_finished?
    end

    def self.backfill_finished?
      Gitlab::SafeRequestStore.fetch(:ml_candidate_latest_metrics_backfill_finished) do
        migration = Gitlab::Database::BackgroundMigration::BatchedMigration.find_for_configuration(
          :gitlab_main_org, BACKFILL_MIGRATION, :ml_candidates, :id, []
        )
        # A fresh install has no record and keeps the history read until the flag removal finalizes the backfill.
        migration.present? && (migration.finished? || migration.finalized?)
      end
    end

    def self.insert_metrics_statement(candidate, metrics, now)
      values = metric_values(candidate, metrics, now)

      connection.exec_insert_all(<<~SQL, "#{name} Insert")
        WITH inserted_metrics AS (
          INSERT INTO ml_candidate_metrics
            (candidate_id, project_id, name, value, step, tracked_at, created_at, updated_at)
          #{Arel::Nodes::ValuesList.new(values).to_sql}
          RETURNING id, candidate_id, project_id, name, value, step, tracked_at, created_at, updated_at
        )
        INSERT INTO ml_candidate_latest_metrics
          (candidate_id, project_id, experiment_id, metric_id, name, value, step, tracked_at, created_at, updated_at)
        SELECT DISTINCT ON (candidate_id, name COLLATE "C")
          candidate_id, project_id,
          (SELECT experiment_id FROM ml_candidates WHERE id = #{connection.quote(candidate.id)} FOR KEY SHARE),
          id, name, value, step, tracked_at, created_at, updated_at
        FROM inserted_metrics
        WHERE value IS NOT NULL
        ORDER BY candidate_id, name COLLATE "C", id DESC
        ON CONFLICT (candidate_id, name) DO UPDATE SET
          experiment_id = excluded.experiment_id,
          metric_id = excluded.metric_id,
          value = excluded.value,
          step = excluded.step,
          tracked_at = excluded.tracked_at,
          updated_at = excluded.updated_at
        WHERE excluded.metric_id > ml_candidate_latest_metrics.metric_id
      SQL
    end

    def self.insert_history(candidate, metrics, now)
      values = metric_values(candidate, metrics, now)

      connection.exec_insert_all(<<~SQL, "#{name} Insert History").to_a
        INSERT INTO ml_candidate_metrics
          (candidate_id, project_id, name, value, step, tracked_at, created_at, updated_at)
        #{Arel::Nodes::ValuesList.new(values).to_sql}
        RETURNING id, name, value
      SQL
    end

    def self.metric_values(candidate, metrics, now)
      metrics.map do |metric|
        [
          candidate.id, candidate.project_id, metric[:name], metric[:value], metric[:step], metric[:tracked_at],
          now, now
        ]
      end
    end

    def self.upsert_latest(candidate, metric_ids)
      candidate_id = connection.quote(candidate.id)

      connection.exec_insert_all(<<~SQL, "#{name} Upsert")
        INSERT INTO ml_candidate_latest_metrics
          (candidate_id, project_id, experiment_id, metric_id, name, value, step, tracked_at, created_at, updated_at)
        SELECT candidate_id, project_id,
          (SELECT experiment_id FROM ml_candidates WHERE id = #{candidate_id} FOR KEY SHARE),
          id, name, value, step, tracked_at, created_at, updated_at
        FROM ml_candidate_metrics
        WHERE candidate_id = #{candidate_id} AND id IN (#{metric_ids.map { |id| connection.quote(id) }.join(', ')})
        ORDER BY name COLLATE "C"
        ON CONFLICT (candidate_id, name) DO UPDATE SET
          experiment_id = excluded.experiment_id,
          metric_id = excluded.metric_id,
          value = excluded.value,
          step = excluded.step,
          tracked_at = excluded.tracked_at,
          updated_at = excluded.updated_at
        WHERE excluded.metric_id > ml_candidate_latest_metrics.metric_id
      SQL
    end

    private_class_method :insert_metrics_statement, :insert_history, :metric_values, :upsert_latest
  end
end
