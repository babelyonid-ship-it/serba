# frozen_string_literal: true

require 'fileutils'
require 'json'
require_relative 'hooks'

module Tooling
  module FileReads
    # Runs RSpec once per spec file, each in a forked child of one booted process.
    #
    # The parent loads spec_helper once (reads recorded under the `boot` scope), then forks one child per spec file.
    # Because every child starts from the same booted state, a lazily loaded file is attributed to each spec file that
    # uses it, not only to the first one that triggered it in a long-lived process.
    #
    # Usage: fork_rspec [rspec options] -- spec_a_spec.rb spec_b_spec.rb
    #
    # Output:
    # - file_reads/file-reads-<slug>.tsv: file, spec file (or `boot`), kind (read|glob).
    # - Each `--out` path of the rspec options: the per-child outputs are merged when they are JSON, dropped otherwise.
    # - Per-test coverage NDJSON is written by the per-test coverage formatter, one file per child.
    #
    # Limitations: no JUnit XML (only JSON reports are merged), and every child reruns the `before(:suite)` hooks, so
    # a shard takes a median of +3 to +12 minutes more than a normal run (per-test coverage pipeline).
    class ForkRunner
      OUT_DIR = 'file_reads'
      OUT_FLAGS = %w[--out -o].freeze
      # Same environment the parallel runner's dry run clears: the knapsack and flaky reports are per process, so
      # every child would overwrite the previous one.
      PER_PROCESS_REPORT_ENV = %w[KNAPSACK_GENERATE_REPORT FLAKY_RSPEC_GENERATE_REPORT].freeze

      attr_reader :rspec_args, :specs

      def self.merge_json_reports(reports)
        examples = reports.flat_map { |report| report['examples'] || [] }
        failed = examples.count { |example| example['status'] == 'failed' }
        pending = examples.count { |example| example['status'] == 'pending' }
        errors = reports.sum { |report| report.dig('summary', 'errors_outside_of_examples_count').to_i }

        {
          'examples' => examples,
          'summary' => {
            'example_count' => examples.size, 'failure_count' => failed, 'pending_count' => pending,
            'errors_outside_of_examples_count' => errors
          }
        }
      end

      def initialize(argv, root: Dir.pwd, env: ENV)
        @rspec_args, @specs = split_args(argv)
        @root = root
        @env = env
      end

      def run
        abort 'fork_rspec: no spec files given' if specs.empty? # rubocop:disable Rails/Exit -- standalone script

        boot
        statuses = specs.each_with_index.map { |spec, index| run_child(spec, index) }
        statuses << 2 if merge_reports > 0
        statuses.max
      end

      # @note `--out PATH`, `--out=PATH` and `-o PATH` get a per-child suffix so children do not overwrite each other.
      def child_args(index)
        rewritten = []
        args = rspec_args.dup
        until args.empty?
          arg = args.shift
          if OUT_FLAGS.include?(arg)
            rewritten.push(arg, part_path(args.shift, index))
          elsif arg.start_with?('--out=')
            rewritten << "--out=#{part_path(arg.delete_prefix('--out='), index)}"
          else
            rewritten << arg
          end
        end
        rewritten
      end

      def out_paths
        paths = []
        args = rspec_args.dup
        until args.empty?
          arg = args.shift
          paths << args.shift if OUT_FLAGS.include?(arg)
          paths << arg.delete_prefix('--out=') if arg.start_with?('--out=')
        end
        paths.uniq
      end

      private

      attr_reader :root, :env

      def split_args(argv)
        separator = argv.index('--')
        return [argv, []] unless separator

        [argv[0...separator], argv[(separator + 1)..]]
      end

      def part_path(path, index)
        "#{path}.#{index}.part"
      end

      def recorder
        Hooks.recorder
      end

      def boot
        PER_PROCESS_REPORT_ENV.each { |name| env.delete(name) }
        env['NO_KNAPSACK'] = '1'

        FileUtils.mkdir_p(File.join(root, OUT_DIR))
        Hooks.install!(root: root)
        $LOAD_PATH.unshift(File.join(root, 'spec'), root)

        require 'rspec/core'
        RSpec::Core::Runner.disable_autorun!

        require 'spec_helper'

        prepare_per_test_coverage
        disconnect_databases
        start_tsv(recorder.rows)
      end

      def per_test_coverage?
        env['CI'] && env['GLCI_PER_TEST_COVERAGE'] == 'true'
      end

      # @note Mirrors the before(:suite) hook in spec/support/rspec.rb, once, so the children do not repeat it.
      def prepare_per_test_coverage
        return unless per_test_coverage?

        Coverage.start(lines: true) unless Coverage.running?
        Rails.application.eager_load!
        Coverage.result(stop: false, clear: true)
      end

      # @note Children must not share the parent's database sockets.
      def disconnect_databases
        return unless defined?(ActiveRecord::Base)

        ActiveRecord::Base.connection_handler.connection_pool_list(:all).each(&:disconnect!)
      end

      def run_child(spec, index)
        pid = fork { exit(child(spec, index)) } # rubocop:disable Rails/Exit -- normal exit so at_exit handlers (gitaly) run
        Process.wait(pid)
        status = $?.exitstatus || 2
        append_child_rows(index)
        status
      end

      def child(spec, index)
        scope = File.expand_path(spec).delete_prefix("#{File.realpath(root)}/")
        recorder.reset!
        recorder.scope = scope

        RSpec.configure do |config|
          # Hooks in before(:suite) (gitaly checks, db setup) run in every child, so they belong to `boot`.
          config.prepend_before(:suite) { Hooks.recorder.scope = Recorder::BOOT_SCOPE }
          config.append_before(:suite) { Hooks.recorder.scope = scope }
          # Registered last, so it runs first among after(:suite) hooks: teardown (gitaly, db) is not the spec's read.
          # An after(:suite) declared in a spec file registers later and still counts as that spec's.
          config.after(:suite) { Hooks.recorder.scope = Recorder::BOOT_SCOPE }
        end

        code = RSpec::Core::Runner.run([*child_args(index), '--', spec], $stderr, $stdout)
        File.write(rows_part_path(index), recorder.to_tsv)
        code
      end

      def rows_part_path(index)
        File.join(root, OUT_DIR, "rows.#{index}.part")
      end

      # @note The TSV grows as children exit, so a shard killed midway (OOM, crash) keeps the reads captured so far.
      #   Artifacts are not uploaded when the job times out, so a timeout still loses them.
      def start_tsv(boot_rows)
        @written = {}
        File.write(tsv_path, '')
        append_rows(boot_rows)
      end

      def append_child_rows(index)
        path = rows_part_path(index)
        return unless File.exist?(path)

        append_rows(Recorder.parse_tsv(File.read(path)))
        File.delete(path)
      end

      def append_rows(rows)
        fresh = rows.each_key.reject { |columns| @written.key?(columns) }
        return if fresh.empty?

        File.open(tsv_path, 'a') do |file|
          file.write(fresh.map { |columns| "#{columns.join("\t")}\n" }.join)
          file.flush
        end
        fresh.each { |columns| @written[columns] = true }
      end

      def tsv_path
        File.join(root, OUT_DIR, "file-reads-#{env.fetch('CI_JOB_NAME_SLUG', 'local')}.tsv")
      end

      def merge_reports
        broken = 0

        out_paths.each do |path|
          parts = specs.each_index.map { |index| part_path(path, index) }

          if path.end_with?('.json')
            reports = parts.filter_map do |part|
              report = read_json_report(part)
              broken += 1 unless report
              report
            end
            File.write(path, JSON.generate(self.class.merge_json_reports(reports))) # rubocop:disable Gitlab/Json -- standard JSON is sufficient
          end

          FileUtils.rm_f(parts)
        end

        broken
      end

      def read_json_report(part)
        JSON.parse(File.read(part)) # rubocop:disable Gitlab/Json -- standard JSON is sufficient
      rescue Errno::ENOENT, JSON::ParserError => e
        warn "fork_rspec: unusable JSON report #{part} (#{e.class}), treating the child as failed"
        nil
      end
    end
  end
end
