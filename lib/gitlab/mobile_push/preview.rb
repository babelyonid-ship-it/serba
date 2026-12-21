# frozen_string_literal: true

module Gitlab
  module MobilePush
    # The facts the app draws when a notification is expanded (long press),
    # for the two to-do types where a glance answers "do I have to open this
    # now?":
    #
    # - `build_failed`: the pipeline's stages, its failed jobs and the last
    #   lines of the first failed job's log.
    # - `review_requested`: the branches, the size of the change, its largest
    #   files and the head pipeline's status.
    #
    # Only ever part of the sealed content of an encrypted push (see
    # Payload#gitlab_data_for), so none of it is readable off the instance.
    # Everything is capped, because the sealed `gitlab` object shares APNs'
    # 4 KB with the alert, and everything is read with the recipient's
    # permissions: the to-do tells them the pipeline failed, not what a job
    # they cannot open printed.
    class Preview
      MAX_STAGES = 8
      MAX_FAILED_JOBS = 3
      # How many failed jobs are loaded to pick from. Also the highest count
      # the app is told.
      FAILED_JOBS_LIMIT = 50
      # How many failed jobs are asked for a log: each one costs queries.
      LOG_JOBS_CHECKED = 5
      MAX_FILES = 4
      LOG_LINES = 5
      # Lines read from the end of the log: section markers and blank lines
      # are dropped before the last LOG_LINES are kept.
      LOG_LINES_READ = 20
      # Bytes read from the end of the log at most: a log can end in one
      # endless line, such as progress output without line breaks.
      LOG_BYTES_READ = 16.kilobytes
      LOG_LINE_BYTES = 100
      NAME_BYTES = 60
      PATH_BYTES = 80
      SECTION_MARKER = /\Asection_(?:start|end):\d+:/

      def initialize(todo, pipeline: nil)
        @todo = todo
        @pipeline = pipeline
      end

      # @note A failure to build a preview never fails the push: the
      #   notification goes out without it.
      def to_h
        case todo.action_name.to_s
        when 'build_failed' then failed_pipeline
        when 'review_requested' then review_request
        else {}
        end.compact_blank
      rescue StandardError => e
        Gitlab::ErrorTracking.track_and_raise_for_dev_exception(e, todo_id: todo.id)
        {}
      end

      private

      attr_reader :todo, :pipeline

      def user
        todo.user
      end

      def failed_pipeline
        return {} unless pipeline && Ability.allowed?(user, :read_pipeline, pipeline)

        jobs = failed_jobs
        {
          stages: stages,
          failed_jobs: listed_jobs(jobs).map { |job| job_row(job) },
          failed_jobs_count: jobs.size,
          **log(jobs)
        }
      end

      # @note The stages up to the last one that ran, so the strip ends where
      #   the pipeline stopped. A long pipeline keeps the last MAX_STAGES.
      def stages
        all = pipeline.stages.to_a
        last_ran = all.rindex { |stage| !stage.status.in?(%w[created skipped]) }
        return [] unless last_ran

        all[0..last_ran].last(MAX_STAGES).map do |stage|
          { name: stage.name.truncate_bytes(NAME_BYTES), status: stage.status }
        end
      end

      # @note The failures that failed the pipeline first, jobs allowed to
      #   fail after them, each group in pipeline order.
      def failed_jobs
        pipeline.latest_statuses.failed.ordered_by_allow_failure_and_stage.first(FAILED_JOBS_LIMIT)
      end

      # @note Only the listed jobs name their stage, so only they have it
      #   loaded.
      def listed_jobs(jobs)
        jobs.first(MAX_FAILED_JOBS).tap do |listed|
          ActiveRecord::Associations::Preloader.new(records: listed, associations: :ci_stage).call
        end
      end

      def job_row(job)
        reason = job.failure_reason
        {
          name: job.name.truncate_bytes(NAME_BYTES),
          stage: job.stage_name.to_s.truncate_bytes(NAME_BYTES),
          allow_failure: job.allow_failure?.presence,
          failure_reason: (reason unless reason == 'unknown_failure')
        }.compact
      end

      # @note The first failed job with a log the recipient may read, among
      #   the first LOG_JOBS_CHECKED. A trigger job has none, and neither has
      #   a job no runner picked up.
      def log(jobs)
        job = jobs.grep(::Ci::Build).first(LOG_JOBS_CHECKED).find do |candidate|
          candidate.has_trace? && Ability.allowed?(user, :read_build_trace, candidate)
        end
        return {} unless job

        { log_job_id: job.id, log_job: job.name.truncate_bytes(NAME_BYTES), log_tail: log_tail(job) }
      end

      # @note A log that cannot be read leaves the rest of the preview intact.
      def log_tail(job)
        raw = job.trace.read { |stream| stream.raw(last_lines: LOG_LINES_READ, max_size: LOG_BYTES_READ) }
        raw = raw.to_s
        # Taken before the scrub: the bytes read can start inside a character,
        # and removing them would hide that the read hit the cap.
        truncated = raw.bytesize >= LOG_BYTES_READ
        raw = raw.scrub('')
        return if raw.blank?

        # A read that stopped inside a line starts with a partial one, which
        # would decide how the parser treats every line after it (timestamps).
        raw = raw.sub(/\A[^\n]*\n/, '') if truncated && raw.include?("\n")
        return if raw.blank?

        # The log viewer's parser: it drops the colour codes, the section
        # markers and the timestamps. A marker it does not recognise (one
        # written without its carriage return) would come through as text.
        ::Gitlab::Ci::Ansi2json.convert(StringIO.new(raw)).lines
          .map { |line| Array(line[:content]).map { |part| part[:text] }.join.rstrip }
          .reject { |line| line.blank? || line.match?(SECTION_MARKER) }
          .last(LOG_LINES)
          .map { |line| line.truncate_bytes(LOG_LINE_BYTES) }
          .join("\n")
      rescue StandardError => e
        Gitlab::ErrorTracking.track_exception(e, todo_id: todo.id, job_id: job.id)
        nil
      end

      def review_request
        merge_request = todo.target
        return {} unless merge_request.is_a?(::MergeRequest)

        {
          source_branch: merge_request.source_branch.truncate_bytes(NAME_BYTES),
          target_branch: merge_request.target_branch.truncate_bytes(NAME_BYTES),
          commits: merge_request.commits_count.to_i,
          pipeline_status: head_pipeline_status(merge_request),
          **change_size(merge_request)
        }
      end

      # @note The sizes cost one Gitaly call that diffs every changed file. A
      #   change over the instance's diff limits goes without them, and the
      #   reviewers of one merge request, who share a batch, share the call,
      #   a failed one included.
      def change_size(merge_request)
        return {} if merge_request.merge_request_diff.overflow?

        stats = ::Gitlab::SafeRequestStore.fetch("mobile_push:diff_stats:#{merge_request.id}") do
          merge_request.diff_stats.to_a
        rescue ::Gitlab::Git::BaseError => e
          Gitlab::ErrorTracking.track_exception(e, todo_id: todo.id, merge_request_id: merge_request.id)
          []
        end
        # A call that failed or timed out comes back empty.
        return {} if stats.empty?

        {
          additions: stats.sum(&:additions),
          deletions: stats.sum(&:deletions),
          files_changed: stats.size,
          files: largest_files(stats)
        }
      end

      def largest_files(stats)
        stats.max_by(MAX_FILES) { |file| file.additions + file.deletions }.map do |file|
          # Gitaly hands the path over as bytes.
          path = ::Gitlab::EncodingHelper.encode_utf8_safe_path(file.path)
          { path: path_tail(path), additions: file.additions, deletions: file.deletions }
        end
      end

      def head_pipeline_status(merge_request)
        head_pipeline = merge_request.head_pipeline
        return unless head_pipeline && Ability.allowed?(user, :read_pipeline, head_pipeline)

        head_pipeline.status
      end

      # @note A long path keeps its end: the file name says more than the
      #   first directories.
      def path_tail(path)
        return path if path.bytesize <= PATH_BYTES

        kept = +''
        path.each_char.reverse_each do |char|
          break if kept.bytesize + char.bytesize > PATH_BYTES - '…'.bytesize

          kept.prepend(char)
        end
        "…#{kept}"
      end
    end
  end
end
