#!/usr/bin/env ruby
# frozen_string_literal: true

# Selects the list of test files to capture per-test coverage for in the current
# scheduled slot.
#
# Slot decision:
# - Mon-Fri UTC: delta query against the CH source-to-test reverse-lookup MV
#   for tests covering recently changed source files, plus newly-added spec
#   files, plus stale-rescue for tests last captured more than
#   STALE_INTERVAL_DAYS ago.
# - Sat-Sun UTC: ask the GitLab API how many maintenance-schedule pipelines
#   have already fired since the most recent Saturday 00:00 UTC. The first
#   weekend slot picks hash-bucket 0, the second picks bucket 1, and every
#   slot after that falls back to the weekday delta path. Slots slide forward
#   if early ones miss, so the bucket sweep is robust to occasional skipped
#   ticks.
#
# Output: five files in OUTPUT_DIR, one per test list (FOSS rspec, EE rspec,
# FOSS and EE rspec whose every example group is tagged :click_house, jest). Rspec lists are consumed by
# generate_rspec_pipeline.rb; the jest list is consumed by
# generate_jest_pipeline.rb. Partition by file extension: paths ending in
# _spec.js route to jest, the rest split FOSS / EE by `ee/` prefix.
#
# Only a file whose top level holds nothing but requires and `describe` blocks,
# each tagged :click_house, with no nested opt-out, moves to a ClickHouse list.
# A partly tagged file stays in the regular list, which skips its ClickHouse
# examples. It can't run in both jobs: both would write rows for
# the same (test_file, source_file) keys with the same timestamp, and the
# ReplacingMergeTree would keep whichever insert landed last instead of the
# union. Nor can it run whole in the ClickHouse job: some untagged examples
# expect ClickHouse to be unconfigured.
#
# Exit codes:
#   0: at least one test queued, queue files written
#   2: queue is empty for this slot (caller should emit skip.yml for the child)
#   1: failure (default Ruby exception)

require 'digest'
require 'fileutils'
require 'json'
require 'net/http'
require 'open3'
require 'optparse'
require 'prism'
require 'time'
require 'uri'

require_relative '../../tooling/quality/test_level'
require_relative '../generate_rspec_pipeline'

module PerTestCoverage
  class SelectTests
    PROJECT_DIR_DEFAULT = 'gitlab-org/gitlab'
    OUTPUT_DIR_DEFAULT = 'tmp'
    FOSS_QUEUE_FILENAME = 'per-test-coverage-queue-foss.txt'
    EE_QUEUE_FILENAME = 'per-test-coverage-queue-ee.txt'
    JEST_QUEUE_FILENAME = 'per-test-coverage-queue-jest.txt'
    FOSS_CLICKHOUSE_QUEUE_FILENAME = 'per-test-coverage-queue-foss-clickhouse.txt'
    EE_CLICKHOUSE_QUEUE_FILENAME = 'per-test-coverage-queue-ee-clickhouse.txt'
    CLICKHOUSE_TAG = :click_house
    # A nested group can opt out of the tag, and `--tag click_house` would then
    # skip it in the ClickHouse job too.
    CLICKHOUSE_OPT_OUT_REGEXP = /(?<!\w)click_house:\s*(?:false|nil)\b/
    REQUIRE_METHODS = %i[require require_relative].freeze
    # A git pathspec with a wildcard must match the whole path, hence the trailing /*.
    SOURCE_FILE_PATHS = %w[
      app lib ee/app ee/lib domains/*/app/* domains/*/lib/* domains/*/ee/app/* domains/*/ee/lib/* config/initializers
    ].freeze
    SPEC_FILE_PATHS = %w[spec ee/spec domains/*/spec/* domains/*/ee/spec/*].freeze
    STALE_INTERVAL_DAYS = 14
    STALE_RESCUE_LIMIT = 100
    EMPTY_QUEUE_EXIT_CODE = 2
    # ClickHouse rejects a query over max_query_size (256 KiB by default), and a
    # delta spanning weeks of master can change thousands of source files. 1,000
    # paths keep each IN list well under the limit even for long paths.
    SOURCE_FILE_BATCH_SIZE = 1_000
    # GitLab pipeline schedule (id 23503) that drives per-test-coverage capture
    # on master. The weekend bucket sweep counts prior pipelines from this
    # schedule to decide which slot of the weekend we're in.
    MAINTENANCE_SCHEDULE_ID = 23503
    COVERAGE_TRIGGER_JOB = 'per-test-coverage:trigger'
    # Matches the export jobs in coverage.gitlab-ci.yml, including parallel
    # names such as "test-coverage:export-per-test-rspec 1/4".
    COVERAGE_EXPORT_JOB_REGEXP = %r{\Atest-coverage:export-per-test-(rspec|jest)(?: \d+/\d+)?\z}
    # The child jobs whose artifacts the exports read, matching their
    # JOB_PATTERN in coverage.gitlab-ci.yml. Other child jobs, such as
    # allow_failure dependency scanning, write no coverage rows.
    COVERAGE_CAPTURE_JOB_REGEXP = %r{\A(?:rspec(?:-ee)? .+|jest(?:-with-fixtures)?) per-test-coverage(?: \d+/\d+)?\z}
    FINISHED_CHILD_STATUSES = %w[success failed].freeze
    # If none of this many recent captures is clean, the base falls back to
    # coverage_captures so one always-failing capture job can't freeze it.
    CLEAN_CAPTURE_LOOKBACK = 12

    # Lightweight git wrapper extracted so the spec can inject a mock without
    # shelling out to a real repo. Uses Open3.capture3 with an argv array so
    # `base_sha` and `paths` are passed straight to git without a shell, even
    # though the values are bounded today (sha from CH, paths from a frozen
    # constant).
    class Git
      Error = Class.new(StandardError)

      def diff_files(base_sha, paths)
        return [] if base_sha.nil? || base_sha.empty?

        fetch_commit(base_sha) unless commit_present?(base_sha)

        # `--diff-filter=ACMR` so we catch added, copied, modified, and renamed
        # files but skip deleted ones (a removed test won't run anyway).
        cmd = ['git', 'diff', '--name-only', '--diff-filter=ACMR', "#{base_sha}..HEAD", '--', *paths]
        stdout, stderr, status = Open3.capture3(*cmd)
        # A failed diff must raise, not return []: silently returning an empty
        # delta once collapsed weekday queues to stale-rescue only for weeks
        # before anyone noticed.
        raise Error, "#{cmd.join(' ')} failed: #{stderr}" unless status.success?

        out = stdout.strip
        out.empty? ? [] : out.split("\n")
      end

      private

      def commit_present?(sha)
        _stdout, _stderr, status = Open3.capture3('git', 'cat-file', '-e', "#{sha}^{commit}")
        status.success?
      end

      # The CI clone is shallow (GIT_DEPTH), so the base commit is usually
      # absent. --depth=1 is enough: `git diff A..B` compares the two trees
      # directly and needs no ancestry between them.
      def fetch_commit(sha)
        puts "[#{self.class.name}] Fetching missing base commit #{sha} before diffing"
        _stdout, stderr, status = Open3.capture3('git', 'fetch', '--depth=1', 'origin', sha)
        raise Error, "git fetch --depth=1 origin #{sha} failed: #{stderr}" unless status.success?
      end
    end

    # Read-only GitLab API client for the weekend-slot lookup and the
    # clean-capture lookup. Every method raises Error on a non-2xx response, a
    # network failure, or a body that is not a JSON array. The spec injects a mock.
    class GitlabApi
      DEFAULT_API_URL = 'https://gitlab.com/api/v4'
      PER_PAGE = 100
      # pipeline_jobs returns at most this many pages and drops the rest.
      # Parent and child pipelines stay far below it; raise it if they grow.
      MAX_JOB_PAGES = 20

      Error = Class.new(StandardError)

      def initialize(
        api_url: ENV.fetch('CI_API_V4_URL', DEFAULT_API_URL),
        project_id: ENV.fetch('CI_PROJECT_ID'),
        private_token: ENV['PROJECT_TOKEN_FOR_CI_SCRIPTS_API_USAGE'])
        @api_url = api_url
        @project_id = project_id
        @private_token = private_token
      end

      # Counts pipelines fired by `schedule_id` whose `created_at` is at or
      # after `since_time` (UTC), excluding `exclude_pipeline_id` (the current
      # pipeline, which would otherwise count itself).
      #
      # `sort=desc` is required: this endpoint returns pipelines oldest-first by
      # default, so without it `per_page=100` only ever sees the schedule's
      # earliest runs (the count of recent pipelines is then always zero, which
      # pins every weekend slot to bucket 0). Newest-first, 100 covers the
      # 2-hourly schedule comfortably (max ~24 pipelines per weekend window). If
      # the cadence ever quickens past that, paginating via the `Link` headers
      # would be the fix.
      def count_schedule_pipelines_since(schedule_id:, since_time:, exclude_pipeline_id: nil)
        schedule_pipelines(schedule_id: schedule_id).count do |pipeline|
          next false if exclude_pipeline_id && pipeline['id'] == exclude_pipeline_id

          Time.parse(pipeline['created_at']) >= since_time
        end
      end

      # One page of the schedule's pipelines, newest first.
      def schedule_pipelines(schedule_id:)
        get_array("pipeline_schedules/#{schedule_id}/pipelines?per_page=#{PER_PAGE}&sort=desc")
      end

      # Trigger jobs of `pipeline_id`. Each carries `downstream_pipeline`
      # (id and status of the child it started), nil until the child exists.
      def pipeline_bridges(pipeline_id)
        get_array("pipelines/#{pipeline_id}/trigger_jobs?per_page=#{PER_PAGE}")
      end

      # Every job in `pipeline_id`, across all pages, without retried jobs.
      # `scopes` keeps only jobs in those statuses, such as %w[failed canceled].
      def pipeline_jobs(pipeline_id, scopes: [])
        scope_query = scopes.map { |scope| "&scope[]=#{scope}" }.join

        (1..MAX_JOB_PAGES).each_with_object([]) do |page, jobs|
          batch = get_array("pipelines/#{pipeline_id}/jobs?per_page=#{PER_PAGE}&page=#{page}#{scope_query}")
          jobs.concat(batch)
          break jobs if batch.size < PER_PAGE
        end
      end

      private

      def get_array(path)
        uri = URI.parse("#{@api_url}/projects/#{@project_id}/#{path}")
        parsed = JSON.parse(http_get(uri))
        raise Error, "GitLab API #{uri} returned non-array: #{parsed.class}" unless parsed.is_a?(Array)

        parsed
      rescue JSON::ParserError, Timeout::Error, SocketError, SystemCallError, IOError, OpenSSL::SSL::SSLError => e
        raise Error, "GitLab API #{uri} failed: #{e.class}: #{e.message}"
      end

      def http_get(uri)
        req = Net::HTTP::Get.new(uri)
        # This endpoint requires a token with read_api scope.
        req['PRIVATE-TOKEN'] = @private_token if @private_token
        res = Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == 'https') do |http|
          http.request(req)
        end
        return res.body if res.code.to_i.between?(200, 299)

        raise Error, "GitLab API #{res.code} for #{uri}: #{res.body.to_s[0, 200]}"
      end
    end

    def initialize( # rubocop:disable Metrics/ParameterLists -- every collaborator is injectable so the spec runs without git, ClickHouse, the GitLab API, or the file system
      clickhouse_client: nil,
      gitlab_api: nil,
      now: Time.now.utc,
      git: Git.new,
      project_path: ENV.fetch('CI_PROJECT_PATH', PROJECT_DIR_DEFAULT),
      output_dir: OUTPUT_DIR_DEFAULT,
      test_file_glob: method(:default_test_file_glob),
      file_exists: File.method(:exist?),
      read_file: File.method(:read))
      @clickhouse_client = clickhouse_client
      @gitlab_api = gitlab_api
      @now = now
      @git = git
      @project_path = project_path
      @output_dir = output_dir
      @test_file_glob = test_file_glob
      @file_exists = file_exists
      @read_file = read_file
    end

    def run!
      queue = weekend_bucket_slot? ? weekend_bucket_queue : weekday_queue
      queue = drop_unrunnable(queue.uniq)

      jest, rspec = queue.partition { |path| jest_test?(path) }
      clickhouse, rspec = rspec.partition { |path| clickhouse_test?(path) }
      foss, ee = partition_by_edition(rspec)
      foss_clickhouse, ee_clickhouse = partition_by_edition(clickhouse)

      FileUtils.mkdir_p(@output_dir)
      File.write(foss_queue_path, foss.join("\n"))
      File.write(ee_queue_path, ee.join("\n"))
      File.write(foss_clickhouse_queue_path, foss_clickhouse.join("\n"))
      File.write(ee_clickhouse_queue_path, ee_clickhouse.join("\n"))
      File.write(jest_queue_path, jest.join("\n"))

      info "Wrote #{foss.size} FOSS rspec, #{ee.size} EE rspec, #{foss_clickhouse.size} FOSS ClickHouse rspec, " \
        "#{ee_clickhouse.size} EE ClickHouse rspec, #{jest.size} jest tests to the queue"

      return unless queue.empty?

      info "Queue is empty for this slot. Caller should emit skip.yml for the child pipeline."
      exit(EMPTY_QUEUE_EXIT_CODE)
    end

    private

    attr_reader :clickhouse_client, :gitlab_api, :now, :git, :project_path

    def info(text)
      puts "[#{self.class.name}] #{text}"
    end

    def file_exists?(path)
      @file_exists.call(path)
    end

    def foss_queue_path
      File.join(@output_dir, FOSS_QUEUE_FILENAME)
    end

    def ee_queue_path
      File.join(@output_dir, EE_QUEUE_FILENAME)
    end

    def jest_queue_path
      File.join(@output_dir, JEST_QUEUE_FILENAME)
    end

    def foss_clickhouse_queue_path
      File.join(@output_dir, FOSS_CLICKHOUSE_QUEUE_FILENAME)
    end

    def ee_clickhouse_queue_path
      File.join(@output_dir, EE_CLICKHOUSE_QUEUE_FILENAME)
    end

    def partition_by_edition(paths)
      paths.partition { |path| !path.match?(Quality::TestLevel::EE_SPEC_PATH) }
    end

    def clickhouse_test?(path)
      return false unless GenerateRspecPipeline::CLICKHOUSE_TEST_LEVELS.include?(test_level_service.level_for(path))

      source = @read_file.call(path)
      source.include?(CLICKHOUSE_TAG.to_s) && !source.match?(CLICKHOUSE_OPT_OUT_REGEXP) &&
        all_example_groups_tagged?(Prism.parse(source).value)
    rescue Quality::TestLevel::UnknownTestLevelError
      false
    end

    # True when the top level holds only requires and at least one `describe`,
    # and each `describe` carries the tag (`:click_house` or `click_house:`;
    # CLICKHOUSE_OPT_OUT_REGEXP has already rejected false and nil). Anything else at the top level returns false,
    # so a file this can't read stays in the regular queue. Tags reached through
    # shared examples aren't visible here.
    def all_example_groups_tagged?(program)
      _requires, groups = program.statements.body.partition { |node| require_call?(node) }

      groups.any? && groups.all? { |node| example_group?(node) && clickhouse_tagged?(node) }
    end

    def require_call?(node)
      node.is_a?(Prism::CallNode) && node.receiver.nil? && REQUIRE_METHODS.include?(node.name)
    end

    def example_group?(node)
      node.is_a?(Prism::CallNode) && node.name == :describe &&
        (node.receiver.nil? || (node.receiver.is_a?(Prism::ConstantReadNode) && node.receiver.name == :RSpec))
    end

    def clickhouse_tagged?(call)
      Array(call.arguments&.arguments).any? do |argument|
        case argument
        when Prism::SymbolNode
          argument.unescaped == CLICKHOUSE_TAG.to_s
        when Prism::KeywordHashNode
          # A splat could carry `click_house: false`, so it counts as untagged.
          argument.elements.none?(Prism::AssocSplatNode) && argument.elements.any? do |element|
            element.key.is_a?(Prism::SymbolNode) && element.key.unescaped == CLICKHOUSE_TAG.to_s
          end
        else
          false
        end
      end
    end

    def test_level_service
      @test_level_service ||= Quality::TestLevel.new(['', 'ee/'])
    end

    # Jest specs live under spec/frontend/ or ee/spec/frontend/ and end in
    # _spec.js. The .js suffix alone is enough to disambiguate from rspec
    # because rspec specs end in _spec.rb.
    def jest_test?(path)
      path.end_with?('_spec.js')
    end

    # True when the current slot is one of the first two weekend slots since
    # Saturday 00:00 UTC, in which case run weekend_bucket_queue. Otherwise
    # (Mon-Fri, or the third weekend slot onward) returns false and the caller
    # runs the weekday delta + stale-rescue path.
    def weekend_bucket_slot?
      !weekend_bucket_index.nil?
    end

    def weekend_bucket_index
      return @weekend_bucket_index if defined?(@weekend_bucket_index)

      @weekend_bucket_index = forced_bucket_index || automatic_weekend_bucket_index
    end

    # A GLCI_PER_TEST_COVERAGE_FORCE_BUCKET of 0 or 1 runs that bucket's
    # full-glob sweep on any day, bypassing both the weekday delta and the
    # weekend API decision. The capture only runs when
    # GLCI_PER_TEST_COVERAGE_DELTA is also true (the pipeline-generate job is
    # gated on it), so both must be set to force a sweep. The force variable
    # stays unset on normal scheduled runs.
    def forced_bucket_index
      raw = ENV['GLCI_PER_TEST_COVERAGE_FORCE_BUCKET'].to_s
      return if raw.empty?

      bucket = Integer(raw, exception: false)
      raise "GLCI_PER_TEST_COVERAGE_FORCE_BUCKET must be 0 or 1, got #{raw.inspect}" unless [0, 1].include?(bucket)

      info "Forcing bucket #{bucket} via GLCI_PER_TEST_COVERAGE_FORCE_BUCKET"
      bucket
    end

    def automatic_weekend_bucket_index
      return unless now.saturday? || now.sunday?

      prior = gitlab_api.count_schedule_pipelines_since(
        schedule_id: MAINTENANCE_SCHEDULE_ID,
        since_time: weekend_start_utc,
        exclude_pipeline_id: current_pipeline_id
      )
      info "GitLab API reports #{prior} prior maintenance pipeline(s) since #{weekend_start_utc.iso8601}"
      case prior
      when 0 then 0
      when 1 then 1
      end
    rescue StandardError => e
      # A token, permission, or transient failure on the slot lookup must not
      # crash the capture. Fall back to the weekday delta path (nil) so the job
      # still produces a queue or a clean empty-queue skip.
      info "Weekend-slot lookup failed (#{e.message}); falling back to the weekday delta path."
      nil
    end

    # Most recent Saturday 00:00 UTC at or before `now`. Used as the anchor for
    # counting prior weekend slots.
    def weekend_start_utc
      days_back = now.saturday? ? 0 : 1
      Time.utc(now.year, now.month, now.day) - (days_back * 86_400)
    end

    def weekday_queue
      delta_tests + stale_rescue_tests
    end

    # ClickHouse keeps coverage rows for deleted and renamed specs forever, so
    # queued paths can point at files that are gone; qa/ specs exist on disk
    # but no child pipeline can run them.
    def drop_unrunnable(paths)
      qa, rest = paths.partition { |path| path.start_with?('qa/') }
      missing, runnable = rest.partition { |path| !file_exists?(path) }

      unless missing.empty?
        info "Dropped #{missing.size} queued file(s) that no longer exist on disk: #{missing.sort.join(', ')}"
      end

      info "Dropped #{qa.size} qa/ file(s) that no child pipeline can run: #{qa.sort.join(', ')}" unless qa.empty?

      runnable
    end

    def delta_tests
      # Helpers and factories under spec/ have their own coverage map rows
      new_spec_files, changed_spec_helpers = git.diff_files(last_capture_sha, SPEC_FILE_PATHS)
        .partition { |path| path.end_with?('_spec.rb', '_spec.js') }
      changed_source_files = git.diff_files(last_capture_sha, SOURCE_FILE_PATHS) + changed_spec_helpers

      tests_for_sources = changed_source_files.empty? ? [] : query_tests_for_source_files(changed_source_files)

      tests_for_sources + new_spec_files
    rescue Git::Error => e
      # Raising would skip stale-rescue, so nothing would be captured and no new
      # captured_sha would be written: the next run would read the same unusable
      # base and fail identically, forever. A clean stale-rescue capture becomes
      # the next base instead.
      info "DEGRADED: delta diff against #{last_capture_sha} failed (#{e.message}). " \
        "Falling back to stale-rescue only for this slot."
      []
    end

    # Up to STALE_RESCUE_LIMIT existing test files not captured within
    # STALE_INTERVAL_DAYS, queued so they get captured again. Deleted and qa/
    # specs can never be captured, so they never leave the stale set and must be
    # removed before the limit, or they hold slots against specs that could have
    # run. qa/ goes in SQL because those files exist on disk; deleted specs need
    # the checkout. The table TTL keeps the full stale set small.
    def stale_rescue_tests
      sql = <<~SQL
        SELECT test_file FROM code_coverage.test_coverage_per_file FINAL
        WHERE ci_project_path = '#{escape_sql_string(project_path)}'
          AND test_file NOT LIKE 'qa/%'
        GROUP BY test_file
        HAVING max(timestamp) < now() - INTERVAL #{STALE_INTERVAL_DAYS} DAY
      SQL

      stale = clickhouse_client.query(sql, format: 'JSONEachRow').map { |row| row['test_file'] } # rubocop:disable Rails/Pluck -- standalone script, ActiveSupport extensions not guaranteed
      missing, existing = stale.partition { |path| !file_exists?(path) }

      info "Skipped #{missing.size} stale-rescue file(s) that no longer exist on disk" unless missing.empty?

      existing.first(STALE_RESCUE_LIMIT)
    end

    def weekend_bucket_queue
      @test_file_glob.call.select do |path|
        stable_hash(path) % 2 == weekend_bucket_index
      end
    end

    def stable_hash(path)
      Digest::SHA256.hexdigest(path).to_i(16)
    end

    # The commit the weekday delta diffs against: the SHA of the newest capture
    # that wrote rows for every spec it queued.
    def last_capture_sha
      @last_capture_sha ||= last_clean_capture_sha || newest_coverage_row_sha
    end

    # SHA of the newest schedule pipeline whose capture lost no coverage rows,
    # or nil when none qualifies or the API fails. It judges the capture jobs,
    # not the child's status, because the child also runs jobs that write no
    # coverage rows.
    def last_clean_capture_sha
      candidates = gitlab_api.schedule_pipelines(schedule_id: MAINTENANCE_SCHEDULE_ID)
        .reject { |pipeline| pipeline['id'] == current_pipeline_id }
        .first(CLEAN_CAPTURE_LOOKBACK)
      api_errors = 0
      # An unreadable candidate counts as not clean: an older clean base only
      # queues more specs, while the coverage_captures fallback can skip lost ones.
      clean = candidates.find do |pipeline|
        clean_capture?(pipeline['id'])
      rescue GitlabApi::Error => e
        api_errors += 1
        info "Skipped capture pipeline #{pipeline['id']}: #{e.message}"
        false
      end

      if clean
        info "Delta base is #{clean['sha']}, from clean capture pipeline #{clean['id']}"
        return clean['sha']
      end

      if api_errors > 0 && api_errors == candidates.size
        info "DEGRADED: clean-capture lookup failed for all #{api_errors} capture pipelines. " \
          "Falling back to the newest SHA in coverage_captures."
        return
      end

      info "DEGRADED: none of the last #{candidates.size} capture pipelines finished cleanly. " \
        "Falling back to the newest SHA in coverage_captures."
      nil
    # A token, permission, or transient API failure must not crash the capture.
    rescue StandardError => e
      info "DEGRADED: clean-capture lookup failed (#{e.message}). " \
        "Falling back to the newest SHA in coverage_captures."
      nil
    end

    def clean_capture?(pipeline_id)
      trigger = gitlab_api.pipeline_bridges(pipeline_id).find { |bridge| bridge['name'] == COVERAGE_TRIGGER_JOB }
      child = trigger&.dig('downstream_pipeline')
      return false unless child && FINISHED_CHILD_STATUSES.include?(child['status'])

      lost_jobs = gitlab_api.pipeline_jobs(child['id'], scopes: %w[failed canceled])
      return false if lost_jobs.any? { |job| job['name'].match?(COVERAGE_CAPTURE_JOB_REGEXP) }

      # An empty queue still gives a passing skip job. A failed child with no
      # capture jobs never ran its queue, for example because its YAML was invalid.
      return false if child['status'] != 'success' && captured_suites(child['id']).empty?

      exports_passed_for?(pipeline_id, child['id'])
    end

    # Both suites must have export jobs. A failed export only matters for a
    # suite the child captured.
    def exports_passed_for?(pipeline_id, child_pipeline_id)
      exports = gitlab_api.pipeline_jobs(pipeline_id).select { |job| job['name'].match?(COVERAGE_EXPORT_JOB_REGEXP) }
      return false unless exports.map { |job| export_suite(job['name']) }.uniq.sort == %w[jest rspec]

      unfinished_suites = exports.reject { |job| job['status'] == 'success' }.map { |job| export_suite(job['name']) }
      unfinished_suites.empty? || (unfinished_suites & captured_suites(child_pipeline_id)).empty?
    end

    # Suites ("rspec", "jest") with at least one capture job in the child. A
    # suite with an empty queue gets a skip job instead, and its export then
    # fails on purpose because it finds no artifacts, so that failure loses no rows.
    def captured_suites(child_pipeline_id)
      @captured_suites ||= {}
      @captured_suites[child_pipeline_id] ||= gitlab_api.pipeline_jobs(child_pipeline_id).filter_map do |job|
        next unless job['name'].match?(COVERAGE_CAPTURE_JOB_REGEXP)

        job['name'].start_with?('jest') ? 'jest' : 'rspec'
      end.uniq
    end

    def export_suite(job_name)
      job_name[COVERAGE_EXPORT_JOB_REGEXP, 1]
    end

    def current_pipeline_id
      ENV['CI_PIPELINE_ID']&.to_i
    end

    def newest_coverage_row_sha
      # argMax picks the SHA of the newest capture by time. A plain
      # max(captured_sha) is a lexicographic string max, which freezes the
      # base on whichever SHA happens to sort highest. qa/ rows come from the
      # E2E export, which writes its own captured_sha on a separate schedule,
      # so counting them would move the base past commits no rspec or jest
      # capture has covered. coverage_captures has one row per capture sha.
      sql = <<~SQL
        SELECT argMax(captured_sha, captured_at) AS sha
        FROM code_coverage.coverage_captures
        WHERE ci_project_path = '#{escape_sql_string(project_path)}' AND NOT is_qa
      SQL
      rows = clickhouse_client.query(sql, format: 'JSONEachRow')
      rows.dig(0, 'sha').to_s
    end

    def query_tests_for_source_files(source_files)
      source_files.each_slice(SOURCE_FILE_BATCH_SIZE).flat_map do |batch|
        escaped = batch.map { |f| "'#{escape_sql_string(f)}'" }.join(', ')
        sql = <<~SQL
          SELECT DISTINCT test_file FROM code_coverage.test_files_by_source_file FINAL
          WHERE ci_project_path = '#{escape_sql_string(project_path)}'
            AND source_file IN (#{escaped})
        SQL
        clickhouse_client.query(sql, format: 'JSONEachRow').map { |row| row['test_file'] }
      end
    end

    # ClickHouse uses standard SQL single-quote escaping (doubled). Project paths come from
    # CI_PROJECT_PATH and source file names come from `git diff --name-only`, so injection
    # is bounded, but a filename containing `'` would otherwise break the query.
    def escape_sql_string(value)
      value.to_s.gsub("'", "''")
    end

    def default_test_file_glob
      Dir.glob('{,domains/*/}{spec,ee/spec}/**/*_spec.{rb,js}')
    end
  end
end

if $PROGRAM_NAME == __FILE__
  options = {}
  OptionParser.new do |opts|
    opts.on('--output-dir DIR', String, "Directory to write queue files into (default: tmp)") do |value|
      options[:output_dir] = value
    end

    opts.on('-h', '--help', 'Prints this help') do
      puts opts
      exit
    end
  end.parse!

  # CLI invocation: build a real ClickHouse client + GitLab API client from env vars.
  require 'gitlab_quality/test_tooling'
  ch_client = GitlabQuality::TestTooling::ClickHouse::Client.new(
    url: ENV.fetch('CLICKHOUSE_URL'),
    database: ENV.fetch('CLICKHOUSE_DATABASE'),
    username: ENV['CLICKHOUSE_USERNAME'],
    password: ENV['GLCI_CLICKHOUSE_METRICS_PASSWORD']
  )
  gitlab_api = PerTestCoverage::SelectTests::GitlabApi.new

  PerTestCoverage::SelectTests.new(
    clickhouse_client: ch_client,
    gitlab_api: gitlab_api,
    **options.compact
  ).run!
end
