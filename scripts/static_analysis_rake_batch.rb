#!/usr/bin/env ruby
# frozen_string_literal: true

if $PROGRAM_NAME == __FILE__
  # Bundler must pick the gem versions before `json` loads, as in `bin/rake`.
  Dir.chdir(File.expand_path('..', __dir__))
  require_relative '../config/boot'
end

require 'io/nonblock'
require 'json'
require 'optparse'

# Runs rake tasks with one Rakefile load and at most one :environment boot, for `scripts/static-analysis`.
# Tasks are written as on the `bin/rake` command line, so `task[arg1,arg2]` passes arguments.
# Each task runs in a forked child, one at a time and in the order given, so a task can't change the
# in-process state later tasks see, and every task runs even when an earlier one fails. A failed boot
# stops the batch. Writes one JSON line per task (keyed by `task`, `stdout`, `stderr`, `exitstatus`
# and `duration`) to `results_path`, which holds the checks' results: the script exits 0 when a check fails.
class StaticAnalysisRakeBatch
  def self.main(argv, rake: Rake.application)
    results_path = nil
    task_names = OptionParser.new do |parser|
      parser.banner = "Usage: #{$PROGRAM_NAME} --results PATH TASK..."
      parser.on('--results PATH', 'File to write one JSON line per task to') { |path| results_path = path }
    end.parse(argv)

    abort 'Missing --results PATH' unless results_path

    rake.standard_exception_handling do
      rake.init('rake', [])
      rake.load_rakefile

      new(task_names, results_path: results_path, rake: rake).run
    end
  end

  # @note A line cut short by a killed batch is skipped, so its task counts as not run.
  def self.read_results(path)
    return [] unless File.exist?(path)

    File.readlines(path).filter_map do |line|
      JSON.parse(line)
    rescue JSON::ParserError
      nil
    end
  end

  def initialize(task_names, results_path:, rake: Rake.application)
    @task_names = task_names
    @results_path = results_path
    @rake = rake
  end

  def run
    File.write(results_path, '')
    booted = false

    task_names.each do |name|
      if !booted && needs_environment?(rake[rake.parse_task_string(name).first])
        # Exits non-zero when the boot fails, so `scripts/static-analysis` reports the remaining tasks as failed.
        rake.standard_exception_handling { rake[:environment].invoke }
        booted = true
      end

      write_result(run_forked(name))
    end
  end

  private

  attr_reader :task_names, :results_path, :rake

  def needs_environment?(task)
    task.prerequisite_tasks.any? do |prerequisite|
      prerequisite.name == 'environment' || needs_environment?(prerequisite)
    end
  end

  def run_forked(name)
    stdout_reader, stdout_writer = IO.pipe
    stderr_reader, stderr_writer = IO.pipe
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    pid = Process.fork do
      exit_status = 1

      begin
        stdout_reader.close
        stderr_reader.close
        # Ruby creates pipes non-blocking. On a full non-blocking pipe, output from `warn` is lost.
        stdout_writer.nonblock = false
        stderr_writer.nonblock = false
        $stdout.reopen(stdout_writer)
        $stderr.reopen(stderr_writer)

        # The same handler and argument parsing as `bin/rake`, so messages and exit codes match a standalone run.
        task_name, args = rake.parse_task_string(name)
        rake.standard_exception_handling { rake[task_name].invoke(*args) }
        exit_status = 0
      rescue SystemExit => e
        exit_status = e.status
      ensure
        flush_output
        # `exit!` skips the at_exit hooks inherited from the parent, which would run once per child.
        exit!(exit_status)
      end
    end

    stdout_writer.close
    stderr_writer.close

    # Drain both pipes while the child runs, so a full pipe can't block it.
    stdout = Thread.new { stdout_reader.read }
    stderr = Thread.new { stderr_reader.read }
    _, status = Process.wait2(pid)

    stderr_output = stderr.value
    stderr_output += "#{name} was terminated by signal #{status.termsig}.\n" if status.signaled?

    {
      task: name,
      # JSON needs valid UTF-8, and a task's output can hold any bytes.
      stdout: stdout.value.scrub,
      stderr: stderr_output.scrub,
      exitstatus: status.exitstatus,
      duration: Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
    }
  ensure
    [stdout_reader, stdout_writer, stderr_reader, stderr_writer].compact.reject(&:closed?).each(&:close)
  end

  # @note A pipe the parent closed leaves nowhere to report the error to.
  def flush_output
    $stdout.flush
    $stderr.flush
  rescue IOError, SystemCallError
    nil
  end

  def write_result(result)
    File.open(results_path, 'a') { |file| file.puts(JSON.generate(result)) }
  end
end

if $PROGRAM_NAME == __FILE__
  require 'rake'

  StaticAnalysisRakeBatch.main(ARGV)
end
