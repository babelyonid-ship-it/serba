# frozen_string_literal: true

require 'fast_spec_helper'
require 'tmpdir'

load File.expand_path('../../scripts/static-analysis', __dir__)

RSpec.describe StaticAnalysis, :aggregate_failures, feature_category: :tooling do
  let(:other_task) { described_class::Task.new(%w[yarn constraints], 1) }
  let(:first_rake_task) { described_class::RakeTask.new('gettext:lint', 135) }
  let(:second_rake_task) { described_class::RakeTask.new('config_lint', 1) }

  describe '.boot_once?' do
    it 'is true by default' do
      stub_env('GLCI_STATIC_ANALYSIS_BOOT_ONCE', nil)

      expect(described_class.boot_once?).to be(true)
    end

    context 'when GLCI_STATIC_ANALYSIS_BOOT_ONCE is false' do
      it 'is false' do
        stub_env('GLCI_STATIC_ANALYSIS_BOOT_ONCE', 'false')

        expect(described_class.boot_once?).to be(false)
      end
    end
  end

  describe '.group_rake_tasks' do
    it 'groups the rake tasks into one batch that pays for one boot' do
      tasks = described_class.group_rake_tasks([first_rake_task, other_task, second_rake_task], boot_once: true)

      expect(tasks.first).to eq(other_task)
      expect(tasks.last).to be_a(described_class::RakeBatch)
      expect(tasks.last.rake_tasks).to eq([first_rake_task, second_rake_task])
      expect(tasks.last.duration).to eq(135 + 1 + described_class::RAKE_BOOT_SECONDS)
      expect(tasks.last.command).to eq(
        %W[scripts/static_analysis_rake_batch.rb --results #{described_class::RAKE_BATCH_RESULTS_PATH}
          gettext:lint config_lint]
      )
    end

    it 'adds no batch without rake tasks' do
      expect(described_class.group_rake_tasks([other_task], boot_once: true)).to eq([other_task])
    end

    context 'when GLCI_STATIC_ANALYSIS_BOOT_ONCE is false' do
      it 'gives each rake task its own process by default' do
        stub_env('GLCI_STATIC_ANALYSIS_BOOT_ONCE', 'false')

        expect(described_class.group_rake_tasks([first_rake_task]).map(&:command)).to eq([%w[bin/rake gettext:lint]])
      end
    end

    context 'when booting once is off' do
      it 'gives each rake task its own process' do
        tasks = described_class.group_rake_tasks([first_rake_task, other_task], boot_once: false)

        expect(tasks.map(&:command)).to eq([%w[yarn constraints], %w[bin/rake gettext:lint]])
        expect(tasks.last.duration).to eq(135 + described_class::RAKE_BOOT_SECONDS)
      end
    end
  end

  describe '.openapi_check_docs_task' do
    it 'starts the task with its pinned environment, so it does not re-run rake' do
      stub_env('OPENAPI_SIMULATE_SAAS', nil)
      config_path = File.expand_path('../../lib/tasks/gitlab/openapi/gitlab.yml', __dir__)

      expect(described_class.openapi_check_docs_task.command).to eq(
        %W[env GITLAB_CONFIG=#{config_path} GITLAB_SIMULATE_SAAS=false bin/rake gitlab:openapi:v3:check_docs]
      )
    end
  end

  describe 'ENABLED_TASKS' do
    it 'keeps the tasks that need their own boot out of the batch' do
      tasks = described_class.group_rake_tasks(described_class::ENABLED_TASKS, boot_once: true)
      batches = tasks.grep(described_class::RakeBatch)
      standalone_rake = tasks.grep_v(described_class::RakeBatch).select { |task| task.command.include?('bin/rake') }

      expect(batches.size).to eq(1)
      expect(batches.first.rake_tasks.map(&:name)).not_to include(
        'lint:static_verification', 'gitlab:openapi:v3:check_docs'
      )
      expect(standalone_rake.map(&:command)).to include(%w[bin/rake lint:static_verification])
    end
  end

  describe described_class::EEOnlyRakeTask do
    it 'is disabled outside EE' do
      allow(Gitlab).to receive(:ee?).and_return(false)

      expect(described_class.new('gettext:updated_check', 30)).not_to be_enabled
    end
  end

  describe '#run_tasks!' do
    let(:dir) { Dir.mktmpdir }
    let(:results_path) { File.join(dir, 'results.jsonl') }
    let(:batch) { described_class::RakeBatch.new([first_rake_task, second_rake_task]) }
    let(:batch_status) { described_class::RakeBatchStatus.new(0) }
    let(:task_results) { [] }

    subject(:analysis) { described_class.new }

    before do
      stub_env('CI_NODE_TOTAL', nil)
      stub_env('CI_NODE_INDEX', nil)
      stub_const("#{described_class}::RAKE_BATCH_RESULTS_PATH", results_path)
      allow(analysis).to receive(:tasks_to_run).and_return([described_class::NodeAssignment.new(1, [batch])])
      allow(Gitlab::Popen).to receive(:popen_with_detail) do |cmd|
        File.write(results_path, task_results.map { |result| "#{Gitlab::Json.generate(result)}\n" }.join)

        Gitlab::Popen::Result.new(cmd, '', '', batch_status, 1.0)
      end
    end

    after do
      FileUtils.rm_rf(dir)
    end

    def task_result(task, exitstatus: 0, stdout: '', stderr: '')
      { task: task, stdout: stdout, stderr: stderr, exitstatus: exitstatus, duration: 2.5 }
    end

    context 'when every task passes' do
      let(:task_results) { [task_result('gettext:lint'), task_result('config_lint')] }

      it 'reports each task' do
        expect { analysis.run_tasks! }.to output(
          a_string_including(
            "$ bin/rake gettext:lint\n==> Finished in 2.5s (expected 135s)",
            "$ bin/rake config_lint\n==> Finished in 2.5s (expected 1s)",
            'All static analyses passed successfully.'
          )
        ).to_stdout
      end
    end

    context 'when a task writes to stderr' do
      let(:task_results) { [task_result('gettext:lint', stderr: 'a warning'), task_result('config_lint')] }

      it 'reports the warning for that task' do
        expect { analysis.run_tasks! }
          .to output(/passed successfully with warnings/).to_stdout
          .and output(a_string_including('**** bin/rake gettext:lint had the following warning(s):', 'a warning'))
          .to_stderr
      end
    end

    context 'when a task fails' do
      let(:task_results) do
        [task_result('gettext:lint', exitstatus: 1, stdout: 'bad PO file'), task_result('config_lint')]
      end

      it 'reports the failed task and exits non-zero' do
        expect { analysis.run_tasks! }
          .to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
          .and output(a_string_including('**** bin/rake gettext:lint failed', 'bad PO file')).to_stdout
      end
    end

    context 'when the batch stops before a task runs' do
      let(:batch_status) { described_class::RakeBatchStatus.new(1) }
      let(:task_results) { [task_result('config_lint')] }

      it 'reports the task as failed' do
        expect { analysis.run_tasks! }
          .to raise_error(SystemExit)
          .and output(a_string_including('bin/rake gettext:lint did not run.')).to_stdout
      end
    end

    context 'when an earlier run left a results file' do
      before do
        File.write(results_path, task_results_from_earlier_run)
        allow(Gitlab::Popen).to receive(:popen_with_detail) do |cmd|
          Gitlab::Popen::Result.new(cmd, '', 'boot failed', described_class::RakeBatchStatus.new(1), 1.0)
        end
      end

      let(:task_results_from_earlier_run) do
        [task_result('gettext:lint'), task_result('config_lint')]
          .map { |result| "#{Gitlab::Json.generate(result)}\n" }.join
      end

      it 'does not report its results' do
        expect { analysis.run_tasks! }
          .to raise_error(SystemExit)
          .and output(a_string_including('bin/rake gettext:lint did not run.', 'bin/rake config_lint did not run.'))
          .to_stdout
      end
    end
  end

  describe 'task selection' do
    let(:static_analysis) { described_class.new }
    let(:changed_files) { ['app/models/user.rb'] }
    let(:license_check) { "scripts/license-check.sh #{described_class.project_path}" }
    let(:changed_files_finder) do
      instance_double(CI::ChangedFiles, get_all_changed_files_in_merged_results_pipeline: changed_files)
    end

    before do
      stub_env('CI_MERGE_REQUEST_EVENT_TYPE', 'merged_result')
      stub_env('RUN_ALL_STATIC_ANALYSIS', nil)
      allow(Gitlab).to receive(:jh?).and_return(false)
      allow(CI::ChangedFiles).to receive(:new).and_return(changed_files_finder)
      allow(static_analysis).to receive(:puts)
    end

    def selected_commands
      static_analysis.selected_tasks.map(&:cmd)
    end

    def gettext_lint_commands
      selected_commands.grep(/gettext:lint/)
    end

    describe '#changed_files' do
      it 'returns the changed files of a merged results pipeline' do
        expect(static_analysis.changed_files).to eq(changed_files)
      end

      context 'when the pipeline is not a merged results pipeline' do
        before do
          stub_env('CI_MERGE_REQUEST_EVENT_TYPE', 'detached')
        end

        it { expect(static_analysis.changed_files).to be_nil }
      end

      context 'when RUN_ALL_STATIC_ANALYSIS is set' do
        before do
          stub_env('RUN_ALL_STATIC_ANALYSIS', 'true')
        end

        it { expect(static_analysis.changed_files).to be_nil }
      end

      context 'when the project is JiHu' do
        before do
          allow(Gitlab).to receive(:jh?).and_return(true)
        end

        it { expect(static_analysis.changed_files).to be_nil }
      end

      context 'when the task selection changes' do
        where(selection_file: %w[
          scripts/static-analysis
          scripts/static_analysis_rake_batch.rb
          tooling/ci/changed_files.rb
          .gitlab/ci/static-analysis.gitlab-ci.yml
        ])

        with_them do
          let(:changed_files) { ['app/models/user.rb', selection_file] }

          it { expect(static_analysis.changed_files).to be_nil }
        end
      end

      context 'when git diff fails' do
        let(:changed_files) { nil }

        it 'runs every task and says why' do
          expect(static_analysis).to receive(:puts).with(/Could not list the files the merge request changes/)

          expect(static_analysis.changed_files).to be_nil
        end
      end
    end

    describe '#selected_tasks' do
      it 'keeps the tasks that have no inputs' do
        expect(selected_commands).to include('bin/rake lint:static_verification', 'bin/rake config_lint')
      end

      it 'lists the skipped tasks' do
        expect(static_analysis).to receive(:puts).with("* #{license_check}")
        expect(static_analysis).to receive(:puts).with('* bin/rake gettext:lint')

        static_analysis.selected_tasks
      end

      it 'does not list the tasks that run' do
        expect(static_analysis).not_to receive(:puts).with('* bin/rake config_lint')

        static_analysis.selected_tasks
      end

      context 'when every task runs' do
        before do
          stub_env('CI_MERGE_REQUEST_EVENT_TYPE', nil)
        end

        it 'selects every task' do
          expect(selected_commands).to eq(described_class::ENABLED_TASKS.map(&:cmd))
        end

        it 'does not print the skipped tasks header' do
          expect(static_analysis).not_to receive(:puts).with(/Skipping tasks/)

          static_analysis.selected_tasks
        end
      end

      describe 'license check' do
        using RSpec::Parameterized::TableSyntax

        where(:changed_file, :selected) do
          'Gemfile'                          | true
          'Gemfile.lock'                     | true
          'Gemfile.next'                     | true
          'Gemfile.next.lock'                | true
          'gems/gitlab-utils/.rubocop.yml'   | true
          'gems/gitlab-utils/gitlab-utils.gemspec' | true
          'vendor/gems/omniauth-gitlab/lib/omniauth/gitlab/version.rb' | true
          'yarn.lock'                        | true
          'package.json'                     | true
          '.yarnrc.yml'                      | true
          'Pipfile'                          | true
          'Pipfile.lock'                     | true
          'config/dependency_decisions.yml'  | true
          'config/license_finder.yml'        | true
          'scripts/license-check.sh'         | true
          'scripts/frontend/yarn_licenses_plugin.sh' | true
          'requirements.txt'                 | true
          'go.mod'                           | true
          'Cargo.lock'                       | true
          'erlang.mk'                        | true
          'GitLab.sln'                       | true
          'vendor/github.com/foo/bar.go'     | true
          'vendor/vendor.json'               | true
          'vendor/manifest'                  | true
          'vendor/Foo.1.0.0.nupkg'           | true
          '.nuget/NuGet.config'              | true
          'vendor.conf'                      | true
          'vendor.json'                      | false
          'workhorse/go.mod'                 | false
          'app/models/user.rb'               | false
          'spec/fixtures/Gemfile.lock'       | false
          'qa/Gemfile.lock'                  | false
        end

        with_them do
          let(:changed_files) { [changed_file] }

          it { expect(selected_commands.include?(license_check)).to eq(selected) }
        end
      end

      describe 'gettext lint' do
        using RSpec::Parameterized::TableSyntax

        where(:changed, :command) do
          ['app/models/user.rb']                                   | nil
          ['locale/gitlab.pot']                                    | 'bin/rake gettext:lint[locale/gitlab.pot]'
          ['locale/gitlab.pot', 'app/models/user.rb']              | 'bin/rake gettext:lint[locale/gitlab.pot]'
          ['locale/de/gitlab.po',
            'locale/gitlab.pot'] | 'bin/rake gettext:lint[locale/de/gitlab.po,locale/gitlab.pot]'
          ['locale/gitlab.pot', 'lib/gitlab/i18n/po_linter.rb']    | 'bin/rake gettext:lint'
          ['lib/gitlab/i18n.rb']                                   | 'bin/rake gettext:lint'
          ['lib/tasks/gettext.rake']                               | 'bin/rake gettext:lint'
          ['Gemfile']                                              | 'bin/rake gettext:lint'
          ['Gemfile.lock']                                         | 'bin/rake gettext:lint'
          ['config/initializers_before_autoloader/001_fast_gettext.rb'] | 'bin/rake gettext:lint'
          ['gems/gitlab-utils/lib/gitlab/utils/strong_memoize.rb'] | 'bin/rake gettext:lint'
          ['locale/xx_DELETED/gitlab.po']                          | nil
          ['locale/xx_DELETED/gitlab.po', 'locale/gitlab.pot']     | 'bin/rake gettext:lint[locale/gitlab.pot]'
          ['locale/de/gitlab.po.orig']                             | nil
          ['jh/locale/de/gitlab.po']                               | nil
        end

        with_them do
          let(:changed_files) { changed }

          it { expect(gettext_lint_commands).to eq(Array(command)) }
        end

        it 'plans the duration of a partial run by file count' do
          allow(changed_files_finder).to receive(:get_all_changed_files_in_merged_results_pipeline)
            .and_return(['locale/gitlab.pot', 'locale/de/gitlab.po'])

          expect(static_analysis.selected_tasks.find { |task| task.cmd.include?('gettext:lint') }.duration).to eq(4)
        end

        context 'when the merge request deletes the POT file' do
          let(:changed_files) { ['locale/gitlab.pot'] }

          before do
            allow(File).to receive(:exist?).and_call_original
            allow(File).to receive(:exist?).with(File.expand_path('../../locale/gitlab.pot', __dir__)).and_return(false)
          end

          it 'lints every file, which reports the missing POT file' do
            expect(gettext_lint_commands).to eq(['bin/rake gettext:lint'])
          end
        end
      end
    end

    describe '.prettier_task' do
      it 'checks only the changed files' do
        expect(described_class.prettier_task.cmd).to eq('tooling/ci/changed_files.rb prettier')
      end

      context 'when RUN_ALL_STATIC_ANALYSIS is set' do
        before do
          stub_env('RUN_ALL_STATIC_ANALYSIS', 'true')
        end

        it 'checks every file' do
          expect(described_class.prettier_task.cmd).to eq('yarn run lint:prettier')
        end
      end
    end

    describe '#tasks_to_run' do
      def assigned_commands
        static_analysis.tasks_to_run(2).flat_map(&:tasks)
          .flat_map { |task| task.is_a?(described_class::RakeBatch) ? task.rake_tasks : [task] }
          .map(&:cmd)
      end

      it 'distributes only the selected tasks across the nodes' do
        expect(assigned_commands).to match_array(selected_commands)
        expect(assigned_commands).not_to include(license_check, 'bin/rake gettext:lint')
      end

      context 'when only PO files change' do
        let(:changed_files) { ['locale/gitlab.pot'] }

        it 'lints them in the shared boot' do
          allow(described_class).to receive(:boot_once?).and_return(true)

          batch = static_analysis.tasks_to_run(2).flat_map(&:tasks).grep(described_class::RakeBatch).first

          expect(batch.command).to include('gettext:lint[locale/gitlab.pot]')
        end
      end
    end
  end
end
