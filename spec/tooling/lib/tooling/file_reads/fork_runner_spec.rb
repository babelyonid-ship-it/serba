# frozen_string_literal: true

require 'fast_spec_helper'
require 'open3'
require 'tmpdir'

require_relative '../../../../../tooling/lib/tooling/file_reads/fork_runner'

RSpec.describe Tooling::FileReads::ForkRunner, feature_category: :tooling do
  let(:argv) do
    %w[-Ispec -rspec_helper --format documentation --format Support::Formatters::JsonFormatter --out rspec/rspec-1.json
      --format RspecJunitFormatter --out rspec/rspec-1.xml -- spec/a_spec.rb spec/b_spec.rb]
  end

  subject(:runner) { described_class.new(argv) }

  describe '#specs and #rspec_args' do
    it 'splits the arguments at --' do
      expect(runner.rspec_args.first(2)).to eq(%w[-Ispec -rspec_helper])
      expect(runner.rspec_args).not_to include('--')
      expect(runner.specs).to eq(%w[spec/a_spec.rb spec/b_spec.rb])
    end

    it 'has no specs without --' do
      expect(described_class.new(%w[--format documentation]).specs).to be_empty
    end
  end

  describe '#child_args' do
    it 'gives every output file a per-child part path' do
      expect(runner.child_args(3)).to eq(
        %w[-Ispec -rspec_helper --format documentation --format Support::Formatters::JsonFormatter
          --out rspec/rspec-1.json.3.part --format RspecJunitFormatter --out rspec/rspec-1.xml.3.part]
      )
    end

    it 'rewrites --out=PATH and -o PATH' do
      runner = described_class.new(%w[--out=a.json -o b.xml -- spec/a_spec.rb])

      expect(runner.child_args(0)).to eq(%w[--out=a.json.0.part -o b.xml.0.part])
    end
  end

  describe '#out_paths' do
    it 'lists the output files once' do
      runner = described_class.new(%w[--out a.json --out=b.xml -o a.json -- spec/a_spec.rb])

      expect(runner.out_paths).to eq(%w[a.json b.xml])
    end
  end

  describe '.merge_json_reports' do
    it 'concatenates the examples and recounts the summary' do
      reports = [
        { 'examples' => [{ 'id' => 'a', 'status' => 'passed' }, { 'id' => 'b', 'status' => 'failed' }],
          'summary' => { 'errors_outside_of_examples_count' => 1 } },
        { 'examples' => [{ 'id' => 'c', 'status' => 'pending' }],
          'summary' => { 'errors_outside_of_examples_count' => 2 } },
        {}
      ]

      expect(described_class.merge_json_reports(reports)).to eq(
        'examples' => reports[0]['examples'] + reports[1]['examples'],
        'summary' => {
          'example_count' => 3, 'failure_count' => 1, 'pending_count' => 1, 'errors_outside_of_examples_count' => 3
        }
      )
    end
  end

  describe 'bin/fork_rspec' do
    let(:bin) { File.expand_path('../../../../../tooling/bin/fork_rspec', __dir__) }
    let(:root) { File.realpath(Dir.mktmpdir) }

    # A stand-in project: its spec_helper reads one file at boot, and each spec file reads a different file.
    before do
      FileUtils.mkdir_p(File.join(root, 'spec'))
      File.write(File.join(root, 'boot.yml'), "---\n")
      File.write(File.join(root, 'one.yml'), "---\n")
      File.write(File.join(root, 'two.yml'), "---\n")
      File.write(File.join(root, 'spec/spec_helper.rb'), "File.read('boot.yml')\n")
      File.write(File.join(root, 'spec/one_spec.rb'), <<~RUBY)
        File.read('one.yml')
        RSpec.describe('one') { it('passes') { expect(1).to eq(1) } }
      RUBY
      File.write(File.join(root, 'spec/two_spec.rb'), <<~RUBY)
        RSpec.describe('two') do
          it('fails') do
            File.read('two.yml')
            expect(1).to eq(2)
          end
        end
      RUBY
    end

    after do
      FileUtils.rm_rf(root)
    end

    it 'attributes reads per spec file, merges the JSON report and returns the worst exit status' do
      _stdout, stderr, status = Open3.capture3(
        { 'CI_JOB_NAME_SLUG' => 'job', 'CI' => nil, 'GLCI_PER_TEST_COVERAGE' => nil }, RbConfig.ruby, bin,
        '-Ispec', '--format', 'json', '--out', 'report.json', '--failure-exit-code', '1', '--',
        'spec/one_spec.rb', 'spec/two_spec.rb', chdir: root
      )

      expect(status.exitstatus).to eq(1), stderr
      expect(File.readlines(File.join(root, 'file_reads/file-reads-job.tsv'), chomp: true)).to contain_exactly(
        "boot.yml\tboot\tread\tspec/spec_helper.rb",
        "one.yml\tspec/one_spec.rb\tread\tspec/one_spec.rb",
        "two.yml\tspec/two_spec.rb\tread\tspec/two_spec.rb"
      )

      report = JSON.parse(File.read(File.join(root, 'report.json'))) # rubocop:disable Gitlab/Json -- standard JSON is sufficient
      expect(report['summary']).to include('example_count' => 2, 'failure_count' => 1)
      expect(Dir.children(root)).not_to include(a_string_ending_with('.part'))
    end

    it 'treats a child killed before it wrote its JSON report as failed and merges the other reports' do
      File.write(File.join(root, 'spec/crash_spec.rb'), <<~RUBY)
        RSpec.describe('crash') { it('is killed') { Process.kill('KILL', Process.pid) } }
      RUBY

      _stdout, stderr, status = Open3.capture3(
        { 'CI_JOB_NAME_SLUG' => 'job', 'CI' => nil, 'GLCI_PER_TEST_COVERAGE' => nil }, RbConfig.ruby, bin,
        '-Ispec', '--format', 'json', '--out', 'report.json', '--', 'spec/one_spec.rb', 'spec/crash_spec.rb',
        chdir: root
      )

      expect(status.exitstatus).to eq(2), stderr
      expect(stderr).to match(/unusable JSON report .*report\.json\.1\.part/)
      report = JSON.parse(File.read(File.join(root, 'report.json'))) # rubocop:disable Gitlab/Json -- standard JSON is sufficient
      expect(report['summary']).to include('example_count' => 1)
      expect(Dir.children(root)).not_to include(a_string_ending_with('.part'))
    end

    it 'keeps the reads of finished children when the parent is killed midway' do
      File.write(File.join(root, 'spec/kill_spec.rb'), <<~RUBY)
        File.read('two.yml')
        Process.kill('KILL', Process.ppid)
        RSpec.describe('kill') { it('runs in the orphaned child') { expect(1).to eq(1) } }
      RUBY

      # Only the parent is killed. The orphaned child still finishes, because capture3 reads its pipes until it exits.
      Open3.capture3(
        { 'CI_JOB_NAME_SLUG' => 'job', 'CI' => nil, 'GLCI_PER_TEST_COVERAGE' => nil }, RbConfig.ruby, bin,
        '-Ispec', '--', 'spec/one_spec.rb', 'spec/kill_spec.rb', chdir: root
      )

      expect(File.readlines(File.join(root, 'file_reads/file-reads-job.tsv'), chomp: true)).to contain_exactly(
        "boot.yml\tboot\tread\tspec/spec_helper.rb",
        "one.yml\tspec/one_spec.rb\tread\tspec/one_spec.rb"
      )
    end
  end
end
