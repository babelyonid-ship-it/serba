# frozen_string_literal: true

module Gitlab
  module BackgroundMigration
    class BackfillMlCandidateLatestMetrics < BatchedMigrationJob
      cursor :id

      operation_name :backfill_ml_candidate_latest_metrics
      feature_category :mlops

      tables_to_check_for_vacuum :ml_candidate_latest_metrics

      UPSERT_SQL = <<~SQL
        WITH RECURSIVE runs AS MATERIALIZED (%{runs}),
        names AS (
          SELECT runs.id AS candidate_id,
            (SELECT name FROM ml_candidate_metrics WHERE candidate_id = runs.id ORDER BY name LIMIT 1) AS name
          FROM runs
          UNION ALL
          SELECT names.candidate_id,
            (
              SELECT name FROM ml_candidate_metrics
              WHERE candidate_id = names.candidate_id AND name > names.name
              ORDER BY name LIMIT 1
            )
          FROM names
          WHERE names.name IS NOT NULL
        )
        INSERT INTO ml_candidate_latest_metrics
          (candidate_id, project_id, experiment_id, metric_id, name, value, step, tracked_at, created_at, updated_at)
        SELECT runs.id, runs.project_id, runs.experiment_id,
          latest.id, latest.name, latest.value, latest.step, latest.tracked_at, latest.created_at, latest.updated_at
        FROM runs
        JOIN names ON names.candidate_id = runs.id AND names.name IS NOT NULL
        CROSS JOIN LATERAL (
          SELECT id, name, value, step, tracked_at, created_at, updated_at
          FROM ml_candidate_metrics
          WHERE candidate_id = names.candidate_id AND name = names.name AND value IS NOT NULL
          ORDER BY id DESC
          LIMIT 1
        ) latest
        ORDER BY runs.id, latest.name COLLATE "C"
        ON CONFLICT (candidate_id, name) DO UPDATE SET
          experiment_id = excluded.experiment_id,
          metric_id = excluded.metric_id,
          value = excluded.value,
          step = excluded.step,
          tracked_at = excluded.tracked_at,
          updated_at = excluded.updated_at
        WHERE excluded.metric_id > ml_candidate_latest_metrics.metric_id
      SQL

      # @note The rule of Ml::CandidateLatestMetric.insert_metrics: the highest metric id with a value wins, so the
      #   backfill and concurrent metric writes converge in any order. Rows insert in byte order of name, like
      #   insert_metrics, so concurrent writes lock a run's rows in one order. FOR KEY SHARE waits for a run promotion.
      #   Names come from a loose index scan, so the cost grows with the names of a run, not with its history.
      def perform
        each_sub_batch do |sub_batch|
          runs = sub_batch.select(:id, :project_id, :experiment_id).lock('FOR KEY SHARE')

          connection.exec_update(format(UPSERT_SQL, runs: runs.to_sql))
        end
      end
    end
  end
end
