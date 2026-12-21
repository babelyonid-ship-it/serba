# frozen_string_literal: true

require 'fast_spec_helper'
require 'rake'
require 'tmpdir'

require_relative '../../scripts/static_analysis_rake_batch'

RSpec.describe StaticAnalysisRakeBatch, :aggregate_failures, feature_category: :tooling do
  let(:rake) { Rake::Application.new }
  let!(:dir) { Dir.mktmpdir }
  let(:results_path) { File.join(dir, 'results.jsonl') }
  let(:log_path) { File.join(dir, 'invocations.log') }

  subject(:run) { described_class.new(task_names, results_path: results_path, rake: rake).run }

  around do |example|
    original = Rake.application
    Rake.application = rake
    example.run
  ensure
    Rake.application = original
    FileUtils.rm_rf(dir)
  end

  before do
    log = log_path
    log_invocation = ->(name) { File.open(log, 'a') { |file| file.puts(name) } }

    Rake::Task.define_task(:environment) { log_invocation.call('environment') }
    Rake::Task.define_task(:plain) do
      log_invocation.call('plain')
      puts 'plain output'
    end
    Rake::Task.define_task(booted: :environment) do
      log_invocation.call('booted')
      puts 'booted output'
      warn 'booted warning'
    end
    Rake::Task.define_task(:with_args, [:paths] => :environment) do |_task, args|
      log_invocation.call("with_args #{args.to_a.join(' ')}")
    end
    Rake::Task.define_task(nested_prerequisite: :environment)
    Rake::Task.define_task(nested: :nested_prerequisite) { log_invocation.call('nested') }
    Rake::Task.define_task(raises: :environment) { raise 'raised in task' }
    Rake::Task.define_task(aborts: :environment) { abort 'aborted in task' }
    Rake::Task.define_task(exits: :environment) { exit 3 }
    Rake::Task.define_task(killed: :environment) { Process.kill('KILL', Process.pid) }
    Rake::Task.define_task(binary_output: :environment) do
      system("printf '\\377\\376'")
      system("printf '\\377' >&2")
    end
    Rake::Task.define_task(pipe_modes: :environment) { puts [$stdout.nonblock?, $stderr.nonblock?].inspect }
    Rake::Task.define_task(sets_state: :environment) do
      ENV['STATIC_ANALYSIS_RAKE_BATCH_SPEC'] = 'set' # rubocop:disable RSpec/EnvAssignment -- runs in a forked child
    end
    Rake::Task.define_task(reads_state: :environment) { puts ENV['STATIC_ANALYSIS_RAKE_BATCH_SPEC'].inspect }
    Rake::Task.define_task(large_output: :environment) do
      2_000.times { puts 'x' * 500 }
      2_000.times { warn 'y' * 500 }
    end
  end

  def results
    described_class.read_results(results_path)
  end

  def result_for(name)
    results.find { |result| result['task'] == name }
  end

  def invocations
    File.readlines(log_path, chomp: true)
  end

  describe '.main' do
    before do
      allow(rake).to receive(:init)
      allow(rake).to receive(:load_rakefile)
    end

    it 'loads the Rakefile and runs the given tasks' do
      described_class.main(['--results', results_path, 'plain'], rake: rake)

      expect(rake).to have_received(:init).with('rake', [])
      expect(rake).to have_received(:load_rakefile)
      expect(results.map { |result| result.values_at('task', 'exitstatus') }).to eq([['plain', 0]])
    end

    it 'aborts without --results' do
      expect { described_class.main(['plain'], rake: rake) }
        .to raise_error(SystemExit)
        .and output("Missing --results PATH\n").to_stderr
      expect(rake).not_to have_received(:load_rakefile)
    end
  end

  describe '.read_results' do
    it 'skips a line cut short' do
      File.write(results_path, "{\"task\":\"plain\",\"exitstatus\":0}\n{\"task\":\"boo")

      expect(results).to eq([{ 'task' => 'plain', 'exitstatus' => 0 }])
    end

    it 'returns nothing without a file' do
      expect(described_class.read_results(File.join(dir, 'missing.jsonl'))).to eq([])
    end
  end

  context 'when tasks pass' do
    let(:task_names) { %w[booted plain nested] }

    it 'keeps their order and boots once, before the first task that needs it' do
      run

      expect(invocations).to eq(%w[environment booted plain nested])
    end

    it "keeps each task's output and exit status apart" do
      run

      expect(result_for('plain')).to include('exitstatus' => 0, 'stdout' => "plain output\n", 'stderr' => '')
      expect(result_for('booted')).to include(
        'exitstatus' => 0, 'stdout' => "booted output\n", 'stderr' => "booted warning\n"
      )
      expect(result_for('booted')['duration']).to be > 0
    end
  end

  context 'when a task is given arguments' do
    let(:task_names) { ['with_args[a.po,b.po]', 'plain'] }

    it 'passes them to the task, boots once and records the task as given' do
      run

      expect(invocations).to eq(['environment', 'with_args a.po b.po', 'plain'])
      expect(result_for('with_args[a.po,b.po]')).to include('exitstatus' => 0)
    end
  end

  context 'when the first task needs the environment through a prerequisite' do
    let(:task_names) { %w[nested booted] }

    it 'boots once, in the parent' do
      run

      expect(invocations).to eq(%w[environment nested booted])
    end
  end

  context 'when the results file holds an earlier run' do
    let(:task_names) { %w[plain] }

    it 'replaces it' do
      File.write(results_path, "{\"task\":\"booted\",\"exitstatus\":0}\n")

      run

      expect(results.pluck('task')).to eq(%w[plain])
    end
  end

  context 'when no task needs the environment' do
    let(:task_names) { %w[plain] }

    it 'does not boot' do
      run

      expect(invocations).to eq(%w[plain])
    end
  end

  context 'when a task fails' do
    let(:task_names) { %w[booted raises nested] }

    it 'still runs the later tasks' do
      run

      expect(results.map { |result| [result['task'], result['exitstatus']] })
        .to eq([['booted', 0], ['raises', 1], ['nested', 0]])
      expect(result_for('raises')['stderr']).to include('rake aborted!', 'raised in task')
    end
  end

  context 'when a task calls abort or exit' do
    let(:task_names) { %w[aborts exits] }

    it 'keeps their exit codes' do
      run

      expect(result_for('aborts')).to include('exitstatus' => 1, 'stderr' => "aborted in task\n")
      expect(result_for('exits')).to include('exitstatus' => 3)
    end
  end

  context 'when a task is killed' do
    let(:task_names) { %w[killed plain] }

    it 'reports the signal and runs the later tasks' do
      run

      expect(result_for('killed')).to include('exitstatus' => nil, 'stderr' => "killed was terminated by signal 9.\n")
      expect(result_for('plain')).to include('exitstatus' => 0)
    end
  end

  context 'when a task writes bytes that are not UTF-8' do
    let(:task_names) { %w[binary_output plain] }

    it 'still records the result' do
      run

      expect(result_for('binary_output'))
        .to include('exitstatus' => 0, 'stdout' => "\uFFFD\uFFFD", 'stderr' => "\uFFFD")
      expect(result_for('plain')).to include('exitstatus' => 0)
    end
  end

  context 'when a task changes the process state' do
    let(:task_names) { %w[sets_state reads_state] }

    it 'does not affect the next task' do
      run

      expect(result_for('reads_state')['stdout']).to eq("nil\n")
    end
  end

  context 'when a task writes more than a pipe holds' do
    let(:task_names) { %w[pipe_modes large_output] }

    it 'writes to blocking pipes and reads all of it' do
      run

      expect(result_for('pipe_modes')['stdout']).to eq("[false, false]\n")
      expect(result_for('large_output')['stdout'].bytesize).to eq(2_000 * 501)
      expect(result_for('large_output')['stderr'].bytesize).to eq(2_000 * 501)
    end
  end

  context 'when the parent has at_exit hooks' do
    let(:task_names) { %w[plain booted] }

    it 'does not run them in the children' do
      parent = Process.pid
      log = log_path
      at_exit { File.open(log, 'a') { |file| file.puts('at_exit') } if Process.pid != parent && File.exist?(log) }

      run

      expect(invocations).not_to include('at_exit')
    end
  end

  context 'when the boot fails' do
    let(:task_names) { %w[plain booted] }

    before do
      rake.options.trace_output = StringIO.new
      Rake::Task[:environment].enhance { raise 'boot failed' }
    end

    it 'exits non-zero after the tasks before the boot' do
      expect { run }.to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }

      expect(results.pluck('task')).to eq(%w[plain])
    end
  end
end
