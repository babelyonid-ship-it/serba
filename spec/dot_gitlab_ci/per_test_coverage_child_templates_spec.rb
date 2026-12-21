# frozen_string_literal: true

# NOTE: Do not remove the parentheses from this require statement!
#       They are necessary so it doesn't match the regex in `scripts/run-fast-specs.sh`,
#       and make the "fast" portion of that suite run slow.
require('fast_spec_helper') # NOTE: Do not remove the parentheses from this require statement!
require 'tempfile'
require 'yaml'

require_relative '../../scripts/generate_rspec_pipeline'

# per-test-coverage:trigger (see .gitlab/ci/per_test_coverage.gitlab-ci.yml)
# merges the rendered rspec and jest child pipeline configs into a single
# child pipeline through three included artifacts. GitLab replaces a top-level
# `stages:` list wholesale with the last included config's rather than unioning
# them, so when the two templates declare different stages the other suite's
# jobs reference a stage that no longer exists and the child pipeline fails to
# create with zero jobs. This guards the invariant that both templates declare
# the same stages.
RSpec.describe 'per-test coverage child pipeline templates', feature_category: :tooling do
  templates_dir = File.expand_path('../../.gitlab/ci/per_test_coverage', __dir__)
  rspec_template = File.join(templates_dir, 'child_pipeline_template.erb')
  jest_template = File.join(templates_dir, 'jest_child_pipeline_template.erb')

  def declared_stages(template_path)
    block = File.read(template_path)[/^stages:\n((?:[ \t]+- .*\n)+)/, 1]
    raise "no top-level stages: block found in #{template_path}" if block.nil?

    block.scan(/^[ \t]+- (.+)$/).flatten.map(&:strip)
  end

  it 'declare the stages the merged child pipeline needs', :aggregate_failures do
    # The merged child must expose every stage its jobs use: `test` for the
    # rspec shards and `test-frontend` for the jest shards. Pinning the list
    # means dropping one (even from both templates) fails here instead of
    # silently breaking a suite when the child pipeline is created.
    expected_stages = %w[test test-frontend]
    expect(declared_stages(rspec_template)).to eq(expected_stages)
    expect(declared_stages(jest_template)).to eq(expected_stages)
  end

  describe 'ClickHouse jobs in the rspec template', :silence_stdout do
    repo_root = File.expand_path('../..', __dir__)
    ci_dir = File.join(repo_root, '.gitlab/ci')

    let(:rspec_template_path) { rspec_template }

    let(:export_job_pattern) do
      Regexp.new(load_ci_yaml(File.read(File.join(ci_dir, 'coverage.gitlab-ci.yml')))
        .dig('test-coverage:export-per-test-rspec', 'variables', 'JOB_PATTERN'))
    end

    def load_ci_yaml(yaml)
      # Psych tags are process-global and the CI YAML loader may have registered `!reference`;
      # unregister it while parsing so `!reference [a, b]` loads as a plain array.
      tag = Psych.load_tags.delete('!reference')
      YAML.safe_load(yaml, permitted_classes: [Symbol], aliases: true)
    ensure
      Psych.load_tags['!reference'] = tag if tag
    end

    # A tier-3 MR label makes the generator skip a pipeline that has only system tests.
    before do
      stub_env('CI_MERGE_REQUEST_LABELS', nil)
    end

    def render(prefix:, files:, clickhouse_files:)
      rspec_files = Tempfile.new(['rspec_files', '.txt']).tap { |f| f.write(files.join("\n")) && f.flush }
      clickhouse_rspec_files = Tempfile.new(['clickhouse_rspec_files', '.txt'])
        .tap { |f| f.write(clickhouse_files.join("\n")) && f.flush }
      output = Tempfile.new(['child', '.yml'])

      GenerateRspecPipeline.new(
        pipeline_template_path: rspec_template_path,
        rspec_files_path: rspec_files.path,
        clickhouse_rspec_files_path: clickhouse_rspec_files.path,
        test_suite_prefix: prefix,
        generated_pipeline_path: output.path,
        max_nodes: 88
      ).generate!

      load_ci_yaml(File.read(output.path))
    ensure
      [rspec_files, clickhouse_rspec_files, output].compact.each(&:close!)
    end

    def clickhouse_jobs(config)
      config.select { |name, _| name.include?(' clickhouse per-test-coverage') }
    end

    it 'renders FOSS ClickHouse jobs that read the FOSS ClickHouse queue', :aggregate_failures do
      config = render(prefix: nil, files: %w[spec/models/a_spec.rb], clickhouse_files: %w[spec/models/b_spec.rb])

      expect(clickhouse_jobs(config).keys).to eq(['rspec unit clickhouse per-test-coverage'])
      expect(config.dig('rspec unit clickhouse per-test-coverage', 'variables', 'RSPEC_TESTS_FILTER_FILE'))
        .to eq('$GLCI_PER_TEST_COVERAGE_QUEUE_FOSS_CLICKHOUSE_PATH')
    end

    it 'renders EE ClickHouse jobs that read the EE ClickHouse queue', :aggregate_failures do
      config = render(prefix: 'ee/', files: %w[ee/spec/models/a_spec.rb],
        clickhouse_files: %w[ee/spec/models/b_spec.rb ee/spec/requests/c_spec.rb])

      expect(clickhouse_jobs(config).keys).to contain_exactly(
        'rspec-ee unit clickhouse per-test-coverage', 'rspec-ee integration clickhouse per-test-coverage'
      )
      expect(config.dig('rspec-ee unit clickhouse per-test-coverage', 'variables', 'RSPEC_TESTS_FILTER_FILE'))
        .to eq('$GLCI_PER_TEST_COVERAGE_QUEUE_EE_CLICKHOUSE_PATH')
    end

    it 'names every rspec job so the export job collects its artifacts' do
      config = render(prefix: 'ee/', files: %w[ee/spec/models/a_spec.rb],
        clickhouse_files: %w[ee/spec/models/b_spec.rb])
      job_names = config.keys.select { |name| name.start_with?('rspec') }

      expect(job_names).to all(match(export_job_pattern))
    end

    it 'runs them the way the regular ClickHouse rspec jobs do', :aggregate_failures do
      base = render(prefix: nil, files: [], clickhouse_files: %w[spec/models/b_spec.rb])
        .fetch('.base-rspec-clickhouse-per-test-coverage')
      shared = load_ci_yaml(File.read(File.join(ci_dir, 'rails/shared.gitlab-ci.yml')))

      expect(base['extends']).to eq(%w[.rspec-base-pg17-clickhouse25 .base-per-test-coverage])
      expect(base.keys).to contain_exactly('extends')
      expect(shared.dig('.rspec-base-pg17-clickhouse25', 'script').last).to include('--tag click_house')
    end

    it 'runs system ClickHouse jobs on the medium runner' do
      stub_env('GLCI_MEDIUM_RUNNER_REQUIRED', 'medium-runner-tag')
      config = render(prefix: 'ee/', files: [], clickhouse_files: %w[ee/spec/features/b_spec.rb])

      expect(config.dig('rspec-ee system clickhouse per-test-coverage', 'tags')).to eq(['medium-runner-tag'])
    end
  end
end
