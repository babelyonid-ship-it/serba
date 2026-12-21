# frozen_string_literal: true

module Gitlab
  module BackgroundMigration
    # Copies every merge_request_diff_commits row that is still missing from the partitioned table on
    # self-managed: rows BackfillMergeRequestDiffCommitsToPartitioned skipped (NULL users, dedup pointer rows)
    # and rows the forward sync trigger never copied. NULL commit users are replaced by the placeholder that
    # BackfillImportedDiffCommitsToPartitioned introduced, to be restored from Gitaly later.
    # Rows with neither a sha nor a metadata pointer can't be recovered, so they're skipped and logged.
    #
    # See https://gitlab.com/gitlab-org/gitlab/-/work_items/602859
    #
    # rubocop: disable Migration/BatchedMigrationBaseClass -- indirectly derives from the correct base class
    class BackfillAllDiffCommitsToPartitioned < BackfillPartitionedTable # rubocop:disable Metrics/ClassLength -- SQL heredocs
      operation_name :backfill_all_diff_commits
      feature_category :code_review_workflow

      # Names the write targets, not the iteration table. The partitioned table name is gone after the
      # self-managed swap, but this job is finalized before it.
      tables_to_check_for_vacuum :merge_request_diff_commits_b5377a7a34, :merge_request_commits_metadata

      cursor :merge_request_diff_id, :relative_order

      # Copies of BackfillImportedDiffCommitsToPartitioned's constants, which the Gitaly restore looks up.
      # Not referenced, because that class can be deleted before this one.
      PLACEHOLDER_NAME = 'Unknown author'
      PLACEHOLDER_EMAIL = 'unknown-author-279868668f7e@noreply.gitlab.invalid'
      # The default organization, where BackfillImportedDiffCommitsToPartitioned created the placeholder too.
      PLACEHOLDER_ORGANIZATION_ID = 1

      COPIED_COLUMNS = %i[
        merge_request_diff_id
        relative_order
        merge_request_commits_metadata_id
        sha
        commit_author_id
        committer_id
        authored_date
        committed_date
        message
      ].freeze

      class DiffCommitUser < ApplicationRecord
        self.table_name = 'merge_request_diff_commit_users'

        def self.find_or_create(name, email, organization_id)
          find_or_create_by!(name: name, email: email, organization_id: organization_id)
        rescue ActiveRecord::RecordNotUnique
          retry
        end
      end

      def perform
        validate_partition_table!

        placeholder_id = DiffCommitUser.find_or_create(
          PLACEHOLDER_NAME, PLACEHOLDER_EMAIL, PLACEHOLDER_ORGANIZATION_ID
        ).id

        skipped = 0

        each_sub_batch do |sub_batch|
          skipped += connection.execute(backfill_sql(sub_batch, placeholder_id)).first['skipped'].to_i
        end

        log_skipped(skipped) if skipped > 0
      end

      private

      def backfill_sql(relation, placeholder_id)
        <<~SQL
          #{sub_batch_cte(relation)}
          #{diff_commits_cte}
          #{pending_commits_cte}
          #{commits_needing_metadata_cte(placeholder_id)}
          #{metadata_keys_cte}
          #{existing_metadata_cte}
          #{inserted_metadata_cte}
          #{inserted_commits_cte}
          SELECT count(*) AS skipped
          FROM pending_commits
          WHERE merge_request_commits_metadata_id IS NULL
            AND sha IS NULL
        SQL
      end

      def sub_batch_cte(relation)
        <<~SQL
          WITH sub_batch AS MATERIALIZED (
            #{relation.select(*COPIED_COLUMNS).limit(sub_batch_size).to_sql}
          ),
        SQL
      end

      # @note project_id comes from merge_request_diffs because the source column is NULL on older rows. The
      #   INNER JOIN drops commits whose diff was deleted, as the original backfill did.
      def diff_commits_cte
        <<~SQL
          diff_commits AS MATERIALIZED (
            SELECT
              sub_batch.*,
              mr_diffs.project_id
            FROM sub_batch
            INNER JOIN merge_request_diffs AS mr_diffs
              ON mr_diffs.id = sub_batch.merge_request_diff_id
            LIMIT #{sub_batch_size}
          ),
        SQL
      end

      # @note Drops rows already copied. Reading all keys from one CTE makes project_id an index condition,
      #   so each probe prunes to a single partition instead of scanning them in order.
      def pending_commits_cte
        <<~SQL
          pending_commits AS MATERIALIZED (
            SELECT diff_commits.*
            FROM diff_commits
            WHERE NOT EXISTS (
              SELECT 1
              FROM #{quoted_partitioned_table} AS partitioned
              WHERE partitioned.project_id = diff_commits.project_id
                AND partitioned.merge_request_diff_id = diff_commits.merge_request_diff_id
                AND partitioned.relative_order = diff_commits.relative_order
            )
            LIMIT #{sub_batch_size}
          ),
        SQL
      end

      # @note NULL users become the placeholder. IDs of users that no longer exist are copied as they are, like
      #   the earlier backfills did; the Gitaly restore looks for both.
      def commits_needing_metadata_cte(placeholder_id)
        <<~SQL
          commits_needing_metadata AS MATERIALIZED (
            SELECT
              pending_commits.merge_request_diff_id,
              pending_commits.relative_order,
              pending_commits.project_id,
              pending_commits.sha,
              COALESCE(pending_commits.commit_author_id, #{Integer(placeholder_id)}) AS commit_author_id,
              COALESCE(pending_commits.committer_id, #{Integer(placeholder_id)}) AS committer_id,
              pending_commits.commit_author_id IS NULL AS author_missing,
              pending_commits.committer_id IS NULL AS committer_missing,
              pending_commits.authored_date,
              pending_commits.committed_date,
              pending_commits.message
            FROM pending_commits
            WHERE pending_commits.merge_request_commits_metadata_id IS NULL
              AND pending_commits.sha IS NOT NULL
            LIMIT #{sub_batch_size}
          ),
        SQL
      end

      # @note One row per (project_id, sha), as ON CONFLICT DO UPDATE can't touch a row twice in one statement.
      #   Copies of a commit can differ (older MR versions dropped the message's trailing newline), so prefer real
      #   users, then the longest message; diff ID and order keep the pick stable across retries.
      def metadata_keys_cte
        <<~SQL
          metadata_keys AS MATERIALIZED (
            SELECT DISTINCT ON (project_id, sha)
              project_id,
              sha,
              commit_author_id,
              committer_id,
              authored_date,
              committed_date,
              message
            FROM commits_needing_metadata
            ORDER BY
              project_id,
              sha,
              author_missing,
              committer_missing,
              length(message) DESC NULLS LAST,
              merge_request_diff_id,
              relative_order
          ),
        SQL
      end

      # @note Looked up first so existing metadata isn't rewritten by the upsert, which costs WAL and dead tuples.
      def existing_metadata_cte
        <<~SQL
          existing_metadata AS MATERIALIZED (
            SELECT
              metadata.id,
              metadata.project_id,
              metadata.sha
            FROM metadata_keys
            INNER JOIN merge_request_commits_metadata AS metadata
              ON metadata.project_id = metadata_keys.project_id
              AND metadata.sha = metadata_keys.sha
            LIMIT #{sub_batch_size}
          ),
        SQL
      end

      # @note DO UPDATE only fires when another writer inserts the same key after existing_metadata ran. It's a
      #   no-op that makes RETURNING include that row, where DO NOTHING would leave the commit uncopied.
      def inserted_metadata_cte
        <<~SQL
          inserted_metadata AS (
            INSERT INTO merge_request_commits_metadata (
              project_id,
              sha,
              commit_author_id,
              committer_id,
              authored_date,
              committed_date,
              message
            )
            SELECT
              project_id,
              sha,
              commit_author_id,
              committer_id,
              authored_date,
              committed_date,
              message
            FROM metadata_keys
            WHERE NOT EXISTS (
              SELECT 1
              FROM existing_metadata
              WHERE existing_metadata.project_id = metadata_keys.project_id
                AND existing_metadata.sha = metadata_keys.sha
            )
            ON CONFLICT (project_id, sha) DO UPDATE SET sha = EXCLUDED.sha
            RETURNING id, project_id, sha
          ),
        SQL
      end

      # @note Rows with neither a pointer nor a sha get no metadata ID and are left out. The legacy columns
      #   added by AddLegacyColumnsToPartitionedMergeRequestDiffCommits stay NULL.
      def inserted_commits_cte
        <<~SQL
          inserted_commits AS (
            INSERT INTO #{quoted_partitioned_table} (
              merge_request_commits_metadata_id,
              merge_request_diff_id,
              project_id,
              relative_order
            )
            SELECT
              COALESCE(pending_commits.merge_request_commits_metadata_id, metadata.id),
              pending_commits.merge_request_diff_id,
              pending_commits.project_id,
              pending_commits.relative_order
            FROM pending_commits
            LEFT JOIN (
              SELECT id, project_id, sha FROM existing_metadata
              UNION ALL
              SELECT id, project_id, sha FROM inserted_metadata
            ) AS metadata
              ON metadata.project_id = pending_commits.project_id
              AND metadata.sha = pending_commits.sha
            WHERE COALESCE(pending_commits.merge_request_commits_metadata_id, metadata.id) IS NOT NULL
            ON CONFLICT (merge_request_diff_id, relative_order, project_id) DO NOTHING
          )
        SQL
      end

      def log_skipped(count)
        ::Gitlab::BackgroundMigration::Logger.info(
          message: 'Skipped diff commits without a sha or a metadata pointer',
          job_class_name: self.class.name,
          start_cursor: start_cursor,
          end_cursor: end_cursor,
          skipped_count: count
        )
      end

      def quoted_partitioned_table
        connection.quote_table_name(partitioned_table)
      end
    end
    # rubocop: enable Migration/BatchedMigrationBaseClass
  end
end
